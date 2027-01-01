module Api
  module V1
    class BroadcastsController < Api::V1::BaseController
      before_action :set_broadcast, only: %i[show update destroy launch pause resume cancel preview]

      RECIPIENTS_SHOWN = 500

      def index
        broadcasts = policy_scope(Broadcast).for_org(current_organization)
                                            .includes(:message_template)
                                            .order(created_at: :desc)
                                            .paginate(page: page, per_page: per_page)
        render_success(
          data: broadcasts.map { |b| serialize(b) },
          meta: meta_attributes(broadcasts)
        )
      end

      def show
        render_success(data: serialize(@broadcast, full: true))
      end

      def create
        broadcast = current_organization.broadcasts.build(broadcast_params.merge(user: current_user))
        authorize broadcast
        Broadcast.transaction do
          broadcast.save!
          sync_recipients!(broadcast)
        end
        render_success(data: serialize(broadcast.reload, full: true), status: :created)
      end

      def update
        Broadcast.transaction do
          @broadcast.update!(broadcast_params)
          sync_recipients!(@broadcast) if audience_given?
        end
        render_success(data: serialize(@broadcast.reload, full: true))
      end

      def destroy
        @broadcast.destroy!
        render_success(data: { id: @broadcast.id })
      end

      # Counts who an audience would reach, before a broadcast exists.
      def audience_preview
        authorize Broadcast
        scope = audience_scope
        render_success(data: {
          opted_in:  scope.opted_in_only.count,
          opted_out: scope.where(opted_in: false).count
        })
      end

      # Renders the template body for one recipient so the user sees exactly
      # what a contact will receive.
      def preview
        contact = if params[:contact_id].present?
                    current_organization.contacts.find(params[:contact_id])
        else
                    @broadcast.contacts.order(:created_at).first
        end
        template = @broadcast.message_template
        return render_error(message: "Choose a template first.") unless template
        return render_error(message: "Add a recipient first.") unless contact

        resolved = Broadcasts::VariableResolver.new(template, @broadcast.template_params).resolve(contact)
        render_success(data: {
          contact:  { id: contact.id, name: contact.name, phone_number: contact.phone_number },
          body:     fill(component_text(template, "BODY"), resolved.variables["body"]),
          header:   fill(component_text(template, "HEADER"), resolved.variables["header"]),
          header_media: resolved.header_media,
          missing:  resolved.missing
        })
      end

      def launch
        errors = Broadcasts::LaunchCheck.call(@broadcast)
        return render_error(message: errors.first, errors: errors) if errors.any?

        scheduled_at = parse_time(params[:scheduled_at]) || Time.current
        if scheduled_at <= 30.seconds.from_now
          @broadcast.update!(status: :scheduled, scheduled_at: Time.current)
          BroadcastsDispatchJob.start(@broadcast)
        else
          @broadcast.update!(status: :scheduled, scheduled_at: scheduled_at)
        end
        render_success(data: serialize(@broadcast.reload, full: true))
      end

      def pause
        @broadcast.pause!("Paused by #{current_user.email}")
        render_success(data: serialize(@broadcast, full: true))
      end

      def resume
        errors = Broadcasts::LaunchCheck.call(@broadcast)
        errors -= [ "Add at least one opted-in contact" ] # nothing left to send just completes
        return render_error(message: errors.first, errors: errors) if errors.any?

        resume_at = @broadcast.scheduled_at.present? && @broadcast.scheduled_at > Time.current && @broadcast.started_at.nil?
        @broadcast.update!(status: :scheduled, pause_reason: nil, paused_at: nil)
        BroadcastsDispatchJob.start(@broadcast) unless resume_at
        render_success(data: serialize(@broadcast.reload, full: true))
      end

      def cancel
        @broadcast.update!(status: :cancelled)
        render_success(data: serialize(@broadcast, full: true))
      end

      private

      def set_broadcast
        @broadcast = policy_scope(Broadcast).find(params[:id])
        authorize @broadcast
      end

      def broadcast_params
        permitted = params.require(:broadcast).permit(:name, :messaging_account_id, :scheduled_at, :message_template_id)
        if params[:broadcast].key?(:template_params)
          raw = params[:broadcast][:template_params]
          permitted[:template_params] = raw.respond_to?(:to_unsafe_h) ? raw.to_unsafe_h.deep_stringify_keys : {}
        end
        # Accounts and templates are looked up inside the organization, so a
        # foreign id 404s instead of attaching another tenant's account.
        if permitted[:messaging_account_id].present?
          current_organization.messaging_accounts.find(permitted[:messaging_account_id])
        end
        if permitted[:message_template_id].present?
          MessageTemplate.for_org(current_organization).find(permitted[:message_template_id])
        end
        permitted
      end

      def audience_given?
        b = params[:broadcast]
        b.key?(:contact_ids) || b.key?(:audience)
      end

      # Audience: { type: "all" } | { type: "tags", tags: [...] } | { type: "contacts", contact_ids: [...] }
      # A bare broadcast[contact_ids] is still accepted.
      def audience_scope
        # wrap_parameters adds an (often empty) params[:broadcast] to every JSON
        # body, so read the audience from wherever it was actually sent.
        wrapped  = params[:broadcast]
        source   = wrapped && (wrapped.key?(:audience) || wrapped.key?(:contact_ids)) ? wrapped : params
        audience = source[:audience] || {}
        contacts = current_organization.contacts

        case audience[:type].to_s
        when "all"  then contacts
        when "tags" then contacts.where("tags && ARRAY[?]::varchar[]", Array(audience[:tags]).map(&:to_s))
        else contacts.where(id: Array(audience[:contact_ids].presence || source[:contact_ids]))
        end
      end

      # Replaces the draft's recipient list with the opted-in contacts of the
      # audience. Opted-out contacts never become recipients.
      def sync_recipients!(broadcast)
        return unless audience_given?

        ids = audience_scope.opted_in_only.pluck(:id)
        broadcast.broadcast_recipients.where.not(contact_id: ids).delete_all
        existing = broadcast.broadcast_recipients.pluck(:contact_id)
        rows = (ids - existing).map { |cid| { broadcast_id: broadcast.id, contact_id: cid, status: "pending", created_at: Time.current, updated_at: Time.current } }
        BroadcastRecipient.insert_all(rows) if rows.any?
        broadcast.refresh_counters!
      end

      def parse_time(value)
        Time.zone.parse(value.to_s) if value.present?
      rescue ArgumentError
        nil
      end

      def component_text(template, type)
        Array(template.components).find { |c| c["type"].to_s.upcase == type }&.dig("text")
      end

      def fill(text, values)
        return nil if text.blank?

        re    = Broadcasts::TemplateVariables::PLACEHOLDER_RE
        names = text.scan(re).flatten.uniq
        names = names.sort_by(&:to_i) if names.all? { |n| n.match?(/\A\d+\z/) }
        texts = Array(values).map { |v| v.is_a?(Hash) ? v["text"] : v }
        lookup = names.zip(texts).to_h
        text.gsub(re) { lookup[Regexp.last_match(1)].to_s }
      end

      def serialize(broadcast, full: false)
        tmpl = broadcast.message_template
        base = {
          id:               broadcast.id,
          name:             broadcast.name,
          status:           broadcast.status,
          messaging_account_id: broadcast.messaging_account_id,
          scheduled_at:     broadcast.scheduled_at,
          started_at:       broadcast.started_at,
          completed_at:     broadcast.completed_at,
          pause_reason:     broadcast.pause_reason,
          total_recipients: broadcast.total_recipients,
          sent_count:       broadcast.sent_count,
          delivered_count:  broadcast.delivered_count,
          read_count:       broadcast.read_count,
          failed_count:     broadcast.failed_count,
          skipped_count:    broadcast.skipped_count,
          progress_percent: broadcast.progress_percent,
          message_template: tmpl ? {
            id: tmpl.id, name: tmpl.name, language: tmpl.language,
            category: tmpl.category, status: tmpl.status
          } : nil,
          created_at:       broadcast.created_at
        }
        return base unless full

        recipients = broadcast.broadcast_recipients.includes(:contact).order(:created_at).limit(RECIPIENTS_SHOWN)
        base.merge(
          message_template_id: broadcast.message_template_id,
          template_params: broadcast.template_params,
          launch_errors:   broadcast.draft? || broadcast.paused? ? Broadcasts::LaunchCheck.call(broadcast) : [],
          recipients:      recipients.map { |r|
            {
              id: r.id, contact_id: r.contact_id, contact_name: r.contact&.name,
              phone_number: r.contact&.phone_number, status: r.status,
              error_message: r.error_message, sent_at: r.sent_at,
              delivered_at: r.delivered_at, read_at: r.read_at
            }
          }
        )
      end
    end
  end
end
