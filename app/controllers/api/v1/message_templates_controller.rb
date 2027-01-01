module Api
  module V1
    class MessageTemplatesController < Api::V1::BaseController
      before_action :set_template, only: %i[show update destroy submit duplicate preview]

      rescue_from ActiveRecord::RecordNotUnique do
        render_error(message: "This account already has a template with this name and language. Choose another name.")
      end

      # GET /api/v1/message_templates
      def index
        templates = policy_scope(MessageTemplate).for_org(current_organization)
        templates = templates.where(status: params[:status])                        if params[:status].present?
        templates = templates.where(messaging_account_id: params[:account_id])      if params[:account_id].present?
        templates = templates.where(category: params[:category])                    if params[:category].present?
        templates = templates.where(language: params[:language])                    if params[:language].present?
        templates = templates.order(created_at: :desc).paginate(page: page, per_page: per_page)
        render_success(
          data: templates.map { |t| serialize(t) },
          meta: meta_attributes(templates)
        )
      end

      # GET /api/v1/message_templates/:id
      def show
        render_success(data: serialize(@template))
      end

      # POST /api/v1/message_templates
      # Saves a draft locally (no Meta call yet).
      def create
        account = policy_scope(MessagingAccount).find(template_params[:messaging_account_id])
        tmpl    = account.message_templates.build(template_params.except(:messaging_account_id))
        tmpl.organization = current_organization
        tmpl.created_by   = current_user
        tmpl.status       = "draft"
        authorize tmpl
        tmpl.save!
        render_success(data: serialize(tmpl), status: :created)
      end

      # PATCH /api/v1/message_templates/:id
      # Draft / rejected: local edit only.
      # Approved: validate, then push edit to Meta (rate-limited).
      def update
        @template.assign_attributes(template_params.except(:messaging_account_id))
        authorize @template

        if @template.approved? && @template.changed?
          result = Templates::EditAtMeta.call(@template)
          return render_error(message: result.error) unless result.success?
        else
          @template.save!
        end

        render_success(data: serialize(@template))
      end

      # DELETE /api/v1/message_templates/:id
      def destroy
        result = Templates::DeleteAtMeta.call(@template)
        return render_error(message: result.error) unless result.success?

        render_success(data: { id: @template.id })
      end

      # POST /api/v1/message_templates/:id/submit
      # Send draft/rejected template to Meta for review.
      def submit
        authorize @template, :submit?
        result = Templates::Submit.call(@template, actor: current_user)
        if result.success?
          render_success(data: serialize(result.template))
        else
          render_error(message: result.error)
        end
      end

      # POST /api/v1/message_templates/:id/duplicate
      def duplicate
        authorize @template, :create?
        copy = @template.dup
        copy.name        = "#{@template.name}_copy"
        copy.status      = "draft"
        copy.provider_id = nil
        copy.submitted_at = copy.approved_at = copy.last_edited_at = copy.rejection_reason = nil
        copy.edit_count_30d = 0
        copy.created_by = current_user
        copy.save!
        render_success(data: serialize(copy), status: :created)
      end

      # POST /api/v1/message_templates/:id/preview
      # Body: { variables: { body: ["val1"], header: ["url"], buttons: ["suffix"] } }
      def preview
        authorize @template, :show?
        variables    = (params[:variables] || {}).to_unsafe_h
        header_media = params[:header_media]

        components = Templates::PayloadBuilder.send_components(
          @template,
          variables:    variables,
          header_media: header_media
        )

        render_success(data: { components: components, template: serialize(@template) })
      end

      # POST /api/v1/message_templates/sync
      # Pull all templates from Meta for a given account (or all accounts).
      def sync
        authorize MessageTemplate.new(organization: current_organization), :sync?

        account_id = params[:messaging_account_id]
        if account_id.present?
          account = policy_scope(MessagingAccount).find(account_id)
          Messaging::TemplateSyncJob.perform_later(account.id)
        else
          Messaging::TemplateSyncJob.perform_later
        end

        render_success(data: { queued: true })
      end

      # POST /api/v1/message_templates/media
      # Upload a header media file for use as a template example handle.
      # Multipart: file (binary), content_type (string)
      def media
        authorize MessageTemplate.new(organization: current_organization), :create?

        uploaded = params[:file]
        return render_error(message: "No file provided", status: :bad_request) unless uploaded.present?

        account = policy_scope(MessagingAccount)
                    .find(params[:messaging_account_id])

        client = Messaging::Providers::MetaWhatsapp::Client.new(account.credentials_object)
        app_id = ENV.fetch("META_APP_ID")

        handle = client.upload_template_media(
          app_id:       app_id,
          io:           uploaded.tempfile,
          filename:     uploaded.original_filename,
          content_type: uploaded.content_type,
          file_length:  uploaded.size
        )

        render_success(data: { handle: handle })
      rescue Messaging::Error => e
        render_error(message: "Media upload failed: #{e.message}")
      end

      private

      def set_template
        @template = policy_scope(MessageTemplate).find(params[:id])
        authorize @template
      end

      def template_params
        template  = params.require(:message_template)
        permitted = template.permit(:name, :language, :category, :messaging_account_id, :parameter_format, :sub_category)
        # A list of free-form objects (Meta's format), which `permit` can't
        # describe: `components: {}` silently drops a list. Templates::Validate
        # checks the content before it goes to Meta.
        if template[:components].is_a?(Array)
          permitted[:components] = template[:components].grep(ActionController::Parameters).map { |c| c.to_unsafe_h }
          permitted.permit!
        end
        permitted
      end

      def serialize(tmpl)
        {
          id:                   tmpl.id,
          name:                 tmpl.name,
          language:             tmpl.language,
          status:               tmpl.status,
          category:             tmpl.category,
          sub_category:         tmpl.sub_category,
          parameter_format:     tmpl.parameter_format,
          components:           tmpl.components,
          provider_id:          tmpl.provider_id,
          quality_score:        tmpl.quality_score,
          rejection_reason:     tmpl.rejection_reason,
          previous_category:    tmpl.previous_category,
          editable_at_meta:     tmpl.editable_at_meta?,
          edit_limit_reached:   tmpl.edit_limit_reached?,
          edit_count_30d:       tmpl.edit_count_30d,
          submitted_at:         tmpl.submitted_at,
          approved_at:          tmpl.approved_at,
          messaging_account_id: tmpl.messaging_account_id,
          created_at:           tmpl.created_at
        }
      end
    end
  end
end
