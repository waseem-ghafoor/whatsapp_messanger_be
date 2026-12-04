module Api
  module V1
    class MessageTemplatesController < Api::V1::BaseController
      before_action :set_template, only: %i[show update destroy]

      def index
        templates = policy_scope(MessageTemplate).for_org(current_organization)
        templates = templates.where(status: params[:status]) if params[:status].present?
        templates = templates.order(created_at: :desc).paginate(page: page, per_page: per_page)
        render_success(
          data: templates.map { |t| serialize(t) },
          meta: meta_attributes(templates)
        )
      end

      def show
        render_success(data: serialize(@template))
      end

      def create
        account = policy_scope(MessagingAccount).find(template_params[:messaging_account_id])
        tmpl = account.message_templates.build(template_params.except(:messaging_account_id))
        tmpl.organization = current_organization
        authorize tmpl
        tmpl.save!
        render_success(data: serialize(tmpl), status: :created)
      end

      def update
        @template.update!(template_params.except(:messaging_account_id))
        render_success(data: serialize(@template))
      end

      def destroy
        @template.destroy!
        render_success(data: { id: @template.id })
      end

      private

      def set_template
        @template = policy_scope(MessageTemplate).find(params[:id])
        authorize @template
      end

      def template_params
        params.require(:message_template).permit(:name, :language, :status, :category, :messaging_account_id, :provider_id, components: [])
      end

      def serialize(tmpl)
        {
          id:                  tmpl.id,
          name:                tmpl.name,
          language:            tmpl.language,
          status:              tmpl.status,
          category:            tmpl.category,
          components:          tmpl.components,
          provider_id:         tmpl.provider_id,
          messaging_account_id: tmpl.messaging_account_id,
          created_at:          tmpl.created_at
        }
      end
    end
  end
end
