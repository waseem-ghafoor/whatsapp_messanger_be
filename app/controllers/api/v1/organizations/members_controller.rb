module Api
  module V1
    module Organizations
      class MembersController < BaseController
        before_action :require_admin!
        before_action :set_membership, only: %i[show update destroy]

        def index
          members = current_organization.memberships.includes(:user).order(created_at: :asc)
          render_success(data: members.map { |m| serialize(m) })
        end

        def show
          render_success(data: serialize(@membership))
        end

        def update
          @membership.update!(role: params[:role])
          render_success(data: serialize(@membership))
        end

        def destroy
          if @membership.user_id == current_user.id
            return render_error(message: "You cannot remove yourself from the organization.")
          end
          @membership.destroy!
          render_success(message: "Member removed.")
        end

        private

        def require_admin!
          render_forbidden unless pundit_user.admin?
        end

        def set_membership
          @membership = current_organization.memberships.find_by!(
            user_id: params[:user_id]
          )
        end

        def serialize(membership)
          {
            user_id:    membership.user_id,
            role:       membership.role,
            email:      membership.user.email,
            name:       membership.user.full_name,
            created_at: membership.created_at.iso8601
          }
        end
      end
    end
  end
end
