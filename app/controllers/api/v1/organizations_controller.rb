module Api
  module V1
    class OrganizationsController < BaseController
      def show
        render_success(data: serialize(current_organization))
      end

      def update
        unless pundit_user.owner?
          return render_forbidden
        end
        current_organization.update!(org_params)
        render_success(data: serialize(current_organization))
      end

      private

      def org_params
        params.permit(:name)
      end

      def serialize(org)
        {
          id:         org.id,
          name:       org.name,
          personal:   org.personal?,
          created_at: org.created_at.iso8601
        }
      end
    end
  end
end
