module Api
  module V1
    # "Forgot password?" — both actions are public. Emails link to the
    # frontend's /reset-password page (UserMailer#reset_password_email),
    # which posts the token back to #update with the new password.
    class PasswordResetsController < BaseController
      include RecaptchaGuard

      skip_before_action :authenticate_user!

      # POST /api/v1/users/password/forgot { email } — the first email plus
      # User::RESET_PASSWORD_MAX_RESENDS resends, each at least
      # User::RESET_PASSWORD_RESEND_INTERVAL apart, per
      # User::RESET_PASSWORD_CYCLE. An unknown email gets the same generic
      # success so this can't be used to probe which addresses have accounts.
      def create
        return if recaptcha_failed?("forgot_password")

        user = User.find_by(email: params[:email].to_s.strip.downcase)
        return render json: { data: { sent: true } }, status: :ok if user.nil?

        user.with_lock do
          if user.reset_password_cycle_expired?
            user.update_columns(reset_password_send_count: 0, reset_password_cycle_started_at: Time.current)
          elsif user.reset_password_resends_remaining.zero?
            return render_refused(user, "You've requested too many reset emails. Please try again tomorrow or contact support.",
                                  code: "resend_limit_reached")
          elsif user.next_reset_password_send_at&.future?
            return render_refused(user, "Please wait a few minutes before requesting another email.", code: "resend_too_soon")
          end

          # Devise issues a fresh token (invalidating the previous email's
          # link) and stamps reset_password_sent_at, which the interval
          # above is measured from.
          user.send_reset_password_instructions
          user.update_columns(reset_password_send_count: user.reset_password_send_count + 1)
        end

        render json: { data: status_for(user).merge(sent: true) }, status: :ok
      end

      # POST /api/v1/users/password/reset { reset_password_token, password,
      # password_confirmation } — sets the new password, then signs the
      # account out everywhere (every existing session token is dropped) so
      # whoever knew the old password loses access. Clicking a link Devise
      # emailed also proves the address, so an unconfirmed sign-up is
      # confirmed too.
      def update
        user = User.reset_password_by_token(
          reset_password_token: params[:reset_password_token].to_s,
          password: params[:password],
          password_confirmation: params[:password_confirmation]
        )

        if user.errors.empty?
          user.confirm unless user.confirmed?
          user.update_columns(tokens: {}, reset_password_send_count: 0, reset_password_cycle_started_at: nil)
          render json: { data: { email: user.email } }, status: :ok
        elsif user.errors[:reset_password_token].any?
          render json: { success: false, message: "This reset link is invalid or has expired. Please request a new one.",
                         code: "invalid_reset_token" }, status: :unprocessable_entity
        else
          render json: { success: false, message: user.errors.full_messages.to_sentence, errors: user.errors.to_hash },
                 status: :unprocessable_entity
        end
      end

      private

      def render_refused(user, message, code:)
        render json: { success: false, message: message, code: code, data: status_for(user) }, status: :too_many_requests
      end

      def status_for(user)
        { resends_remaining: user.reset_password_resends_remaining, next_resend_at: user.next_reset_password_send_at&.iso8601 }
      end
    end
  end
end
