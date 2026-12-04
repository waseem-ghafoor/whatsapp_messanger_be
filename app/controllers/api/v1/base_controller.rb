module Api
  module V1
    class BaseController < ActionController::API
      include DeviseTokenAuth::Concerns::SetUserByToken
      include Pundit::Authorization
      include Paginatable

      rescue_from ActiveRecord::RecordNotFound, with: :render_not_found
      rescue_from ActiveRecord::RecordInvalid, with: :render_record_invalid
      rescue_from ActiveRecord::InvalidForeignKey, with: :render_invalid_foreign_key
      rescue_from Pundit::NotAuthorizedError, with: :render_forbidden

      before_action :authenticate_user!

      private

      def authenticate_user!
        @resource ||= set_user_by_token(:api_v1_user)
        render_error(message: "Authentication required.", status: :unauthorized) unless current_user
      end

      def current_user
        @resource
      end

      # The Organization the authenticated user is currently acting on behalf of.
      # Defaults to the first organization the user owns (personal org).
      def current_organization
        @current_organization ||= current_user
          &.memberships
          &.includes(:organization)
          &.order(created_at: :asc)
          &.first
          &.organization
      end

      def current_membership
        @current_membership ||= current_user
          &.memberships
          &.find_by(organization: current_organization)
      end

      # Override Pundit's default so policies receive a PunditContext instead of
      # a raw User.  PunditContext carries user, organization, and membership so
      # policies can enforce role-level rules (e.g. members cannot create tokens).
      def pundit_user
        @pundit_user ||= PunditContext.new(current_user, current_organization, current_membership)
      end

      def serialize_label(label)
        { id: label.id, name: label.name, color: label.color }
      end

      def render_error(message: "Something went wrong.", errors: {}, status: :unprocessable_entity)
        render json: { success: false, message: message, errors: errors }, status: status
      end

      def render_not_found
        render_error(message: "Record not found.", status: :not_found)
      end

      def render_record_invalid(exception)
        render_error(message: "Validation failed.", errors: exception.record.errors.to_hash, status: :unprocessable_entity)
      end

      # Backstop for any FK violation an action-specific check didn't
      # already catch — never let one leak out as a raw 500.
      def render_invalid_foreign_key(_exception)
        render_error(message: "This action conflicts with related records that still exist.", status: :conflict)
      end

      def render_forbidden
        render_error(message: "You are not authorized to perform this action.", status: :forbidden)
      end
    end
  end
end
