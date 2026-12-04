module Api
  module V1
    module Organizations
      class InvitationsController < BaseController
        before_action :require_admin!

        # POST /api/v1/organization/invitations
        # Invite an existing user by email and add them as a member immediately.
        # (Full async invite flow with mailer is a future enhancement.)
        def create
          invitee = User.find_by(email: params[:email]&.downcase&.strip)
          unless invitee
            return render_error(message: "No account found for that email address.", status: :not_found)
          end

          if current_organization.memberships.exists?(user: invitee)
            return render_error(message: "That user is already a member of this organization.")
          end

          role = params.fetch(:role, "member")
          unless Membership::ROLES.include?(role)
            return render_error(message: "Invalid role.")
          end

          membership = current_organization.memberships.create!(user: invitee, role: role)
          render_success(
            data: {
              user_id:    membership.user_id,
              role:       membership.role,
              email:      invitee.email,
              name:       invitee.full_name,
              created_at: membership.created_at.iso8601
            },
            message: "Member added.",
            status: :created
          )
        end

        private

        def require_admin!
          render_forbidden unless pundit_user.admin?
        end
      end
    end
  end
end
