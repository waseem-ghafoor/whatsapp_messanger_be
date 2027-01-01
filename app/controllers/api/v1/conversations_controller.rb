module Api
  module V1
    class ConversationsController < Api::V1::BaseController
      include Rails.application.routes.url_helpers
      before_action :set_conversation, only: %i[show update assign label unlabel refresh_profile]

      def index
        scope         = policy_scope(Conversation)
        channel_stats = channel_stats_for(scope)
        conversations = scope.includes(:messaging_account).order(last_message_at: :desc)

        if params[:channel].present?
          return render_channel_error unless MessagingAccount.channels.key?(params[:channel])
          conversations = conversations.joins(:messaging_account)
                                       .where(messaging_accounts: { channel: params[:channel] })
        end

        conversations = conversations.where(priority: params[:priority]) if params[:priority].present?
        conversations = conversations.assigned_to(params[:assigned_user_id]) if params[:assigned_user_id].present?
        conversations = conversations.unassigned if params[:unassigned] == "true"
        conversations = conversations.for_team(params[:team_id]) if params[:team_id].present?
        conversations = conversations.with_label(params[:label_id]) if params[:label_id].present?
        conversations = conversations.search_contact(params[:q]) if params[:q].present?

        counts        = conversations.reorder(nil).group(:status).count
        conversations = conversations.where(status: params[:status]) if params[:status].present?
        conversations = conversations.paginate(page: page, per_page: per_page)

        render_success(
          data: conversations.map { |c| serialize_summary(c) },
          meta: meta_attributes(conversations).merge(channels: channel_stats, status_counts: Conversation.statuses.keys.index_with { |k| counts[k].to_i })
        )
      end

      def show
        # Opening a conversation counts as reading it. update_columns skips
        # callbacks and leaves updated_at alone, so list ordering is unaffected.
        if @conversation.unread_count.positive?
          @conversation.update_columns(unread_count: 0)
          Realtime.conversation_changed(@conversation)
        end
        Notification.mark_read!(current_user, current_organization, conversation_id: @conversation.id)

        # Page 1 is the newest messages (page 2 the ones before them, ...),
        # returned oldest-first for display. Paging oldest-first hid every
        # message past the first page once a conversation outgrew it.
        messages = @conversation.messages
                                .order(created_at: :desc)
                                .paginate(page: page, per_page: per_page)

        render_success(data: {
          meta:     serialize_meta(@conversation),
          messages: messages.reverse.map { |m| serialize_message(m) },
          events:   @conversation.status_events.includes(:user).order(:created_at).map { |e| serialize_event(e) }
        })
      end

      def update
        attrs = conversation_params
        if attrs[:status].present?
          return render_assign_error(:status) unless Conversation.statuses.key?(attrs[:status])
          if attrs[:status] == "snoozed" && attrs[:snoozed_until].blank?
            return render_error(message: "snoozed_until is required to snooze.", status: :unprocessable_entity)
          end
          @conversation.change_status!(attrs[:status], by: current_user,
                                       snoozed_until: attrs[:snoozed_until].presence&.then { |t| Time.zone.parse(t.to_s) })
          attrs = attrs.except(:status, :snoozed_until)
        end
        @conversation.update!(attrs) if attrs.present?
        render_success(data: serialize_meta(@conversation))
      end

      def assign
        authorize @conversation, :assign?
        attrs = {}
        if params.key?(:user_id)
          attrs[:assigned_user] = params[:user_id].present? ? User.find_by(id: params[:user_id]) : nil
          return render_assign_error(:assigned_user) if params[:user_id].present? && attrs[:assigned_user].nil?
        end
        if params.key?(:team_id)
          attrs[:team] = params[:team_id].present? ? Team.find_by(id: params[:team_id]) : nil
          return render_assign_error(:team) if params[:team_id].present? && attrs[:team].nil?
        end
        @conversation.assign_attributes(attrs)
        @conversation.save!
        render_success(data: serialize_meta(@conversation))
      end

      # Re-reads the contact's name and photo from the provider on demand.
      # Profile photo links expire, so the stored one may no longer load.
      def refresh_profile
        Messaging::FetchContactProfileJob.perform_now(@conversation.id, force: true)
        render_success(data: serialize_meta(@conversation.reload))
      end

      def label
        label = current_organization.labels.find(params[:label_id])
        @conversation.labelings.find_or_create_by!(label: label)
        render_success(data: serialize_meta(@conversation))
      end

      def unlabel
        label = current_organization.labels.find(params[:label_id])
        @conversation.labelings.where(label: label).destroy_all
        render_success(data: serialize_meta(@conversation))
      end

      def bulk_update
        ids    = Array(params[:conversation_ids])
        convos = policy_scope(Conversation).where(id: ids)

        attrs = bulk_attrs
        if attrs[:assigned_user_id].present? &&
           !Membership.exists?(organization_id: current_organization.id, user_id: attrs[:assigned_user_id])
          return render_assign_error(:assigned_user)
        end
        if attrs[:status].present?
          return render_assign_error(:status) unless Conversation.statuses.key?(attrs[:status])
          if attrs[:status] == "snoozed" && params[:snoozed_until].blank?
            return render_error(message: "snoozed_until is required to snooze.", status: :unprocessable_entity)
          end
        end

        status = attrs.delete(:status)
        until_time = params[:snoozed_until].presence&.then { |t| Time.zone.parse(t.to_s) }
        convos.update_all(attrs) if attrs.present?
        convos.find_each { |c| c.change_status!(status, by: current_user, snoozed_until: until_time) } if status
        render_success(data: { updated: convos.count })
      end

      private

      def set_conversation
        @conversation = policy_scope(Conversation).find(params[:id])
        authorize @conversation
      end

      def conversation_params
        params.require(:conversation).permit(:status, :priority, :snoozed_until)
      end

      # Per-channel conversation and unread totals, ignoring the channel filter,
      # so the inbox switcher can show a badge on every channel at once.
      def channel_stats_for(scope)
        rows = scope.joins(:messaging_account)
                    .group("messaging_accounts.channel")
                    .pluck(Arel.sql("messaging_accounts.channel"),
                           Arel.sql("COUNT(conversations.id)"),
                           Arel.sql("COALESCE(SUM(conversations.unread_count), 0)"))

        MessagingAccount.channels.keys.index_with do |channel|
          _, total, unread = rows.find { |r| r[0] == channel }
          { conversations: total.to_i, unread: unread.to_i }
        end
      end

      def render_assign_error(field)
        render_error(message: "#{field.to_s.humanize} not found.", status: :unprocessable_entity)
      end

      def render_channel_error
        render_error(message: "Unknown channel: #{params[:channel]}", status: :unprocessable_entity)
      end

      def bulk_attrs
        allowed = %i[status assigned_user_id priority]
        params.permit(*allowed).to_h.compact
      end

      def serialize_summary(c)
        last = c.messages.order(created_at: :desc).first
        {
          id:              c.id,
          contact_id:      c.contact_id,
          contact_name:    c.contact_name.presence || c.contact_phone_number,
          contact_phone:   c.contact_phone_number,
          contact_avatar_url: c.contact_avatar_url,
          channel:         c.messaging_account.channel,
          last_message:    last&.body,
          last_message_at: c.last_message_at,
          unread_count:    c.unread_count,
          status:          c.status,
          priority:        c.priority,
          assigned_user:   serialize_assigned_user(c.assigned_user),
          team:            c.team ? { id: c.team.id, name: c.team.name } : nil,
          labels:          c.labels.map { |l| serialize_label(l) },
          sla_breach_at:   c.sla_breach_at
        }
      end

      def serialize_meta(c)
        {
          id:              c.id,
          contact_id:      c.contact_id,
          contact_name:    c.contact_name.presence || c.contact_phone_number,
          contact_phone:   c.contact_phone_number,
          contact_avatar_url: c.contact_avatar_url,
          channel:         c.messaging_account.channel,
          status:          c.status,
          priority:        c.priority,
          snoozed_until:   c.snoozed_until,
          resolved_at:     c.resolved_at,
          assigned_user:   serialize_assigned_user(c.assigned_user),
          team:            c.team ? { id: c.team.id, name: c.team.name } : nil,
          labels:          c.labels.map { |l| serialize_label(l) },
          sla_policy:      c.sla_policy ? { id: c.sla_policy.id, name: c.sla_policy.name } : nil,
          first_response_at: c.first_response_at,
          sla_breach_at:   c.sla_breach_at,
          last_inbound_at:  c.last_inbound_at,
          messaging_account_id: c.messaging_account_id
        }
      end

      def serialize_event(e)
        {
          id:            e.id,
          from_status:   e.from_status,
          to_status:     e.to_status,
          reason:        e.reason,
          snoozed_until: e.snoozed_until,
          user:          e.user ? { id: e.user.id, name: e.user.full_name } : nil,
          created_at:    e.created_at
        }
      end

      def serialize_assigned_user(user)
        user ? { id: user.id, name: user.full_name } : nil
      end

      def serialize_message(m)
        base = {
          id:             m.id,
          direction:      m.direction,
          message_type:   m.message_type,
          body:           m.body,
          status:         m.status,
          created_at:     m.created_at,
          failure_reason: m.error_message
        }

        if m.message_medium.present?
          med = m.message_medium
          media_url = if med.file.attached?
            rails_blob_url(med.file, disposition: "inline")
          else
            med.url
          end
          base[:media] = {
            url:       media_url,
            mime_type: med.mime_type,
            filename:  med.filename,
            caption:   med.caption
          }
        end

        base
      end
    end
  end
end
