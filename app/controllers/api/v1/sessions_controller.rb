module Api
  module V1
    class SessionsController < DeviseTokenAuth::SessionsController
      include RecaptchaGuard

      def create
        return if recaptcha_failed?("login")

        super
      end

      private

      # The right password for an account whose email isn't confirmed yet —
      # `code` lets the sign-in page offer "Resend email" (see
      # EmailConfirmationsController#resend) instead of a bare error.
      def render_create_error_not_confirmed
        message = "Please confirm your email address first. We sent a confirmation link to #{@resource.email}."
        render json: {
          success: false,
          code: "email_not_confirmed",
          message: message,
          errors: [ message ],
          data: { email: @resource.email, resends_remaining: @resource.resends_remaining,
                  next_resend_at: @resource.next_confirmation_resend_at&.iso8601 }
        }, status: :unauthorized
      end
    end
  end
end
