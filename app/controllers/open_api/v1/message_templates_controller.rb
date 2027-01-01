module OpenApi
  module V1
    class MessageTemplatesController < OpenApi::V1::BaseController
      # GET /open_api/v1/message_templates
      def index
        templates = MessageTemplate
                      .for_org(current_organization)
                      .approved
                      .order(created_at: :desc)
                      .paginate(page: page, per_page: per_page)

        render_success(
          data: templates.map { |t| serialize(t) },
          meta: meta_attributes(templates)
        )
      end

      # GET /open_api/v1/message_templates/:id
      def show
        tmpl = MessageTemplate.for_org(current_organization).approved.find(params[:id])
        render_success(data: serialize(tmpl))
      rescue ActiveRecord::RecordNotFound
        render_error("Template not found", NOT_FOUND, :not_found)
      end

      private

      def serialize(tmpl)
        {
          id:               tmpl.id,
          name:             tmpl.name,
          language:         tmpl.language,
          category:         tmpl.category,
          components:       tmpl.components,
          parameter_format: tmpl.parameter_format,
          created_at:       tmpl.created_at
        }
      end
    end
  end
end
