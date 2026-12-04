module Api
  module V1
    class ApiApplicationsController < BaseController
      before_action :set_application, only: %i[show update destroy]

      def index
        apps = policy_scope(ApiApplication).order(created_at: :desc).paginate(page: page, per_page: per_page)
        render_success(data: apps.map { |a| serialize(a) }, meta: meta_attributes(apps))
      end

      def show
        render_success(data: serialize(@application))
      end

      def create
        authorize ApiApplication
        app = ApiApplication.create!(app_params.merge(user: current_user, organization: current_organization))
        render_success(data: serialize(app), message: "Application created.", status: :created)
      end

      def update
        @application.update!(app_params)
        render_success(data: serialize(@application))
      end

      def destroy
        @application.destroy!
        render_success(message: "Application deleted.")
      end

      private

      def set_application
        @application = ApiApplication.for_owner(current_organization).find(params[:id])
      end

      def app_params
        params.permit(:name, :description, :status)
      end

      def serialize(app)
        {
          id:          app.id,
          name:        app.name,
          description: app.description,
          status:      app.status,
          created_at:  app.created_at.iso8601,
          updated_at:  app.updated_at.iso8601
        }
      end
    end
  end
end
