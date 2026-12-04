module Api
  module V1
    # Email confirmation for accounts made on the manual sign-up page (see
    # User#email_confirmation_required). Both actions are public — the
    # user can't sign in until they've confirmed.
    class EmailConfirmationsController < BaseController
      skip_before_action :authenticate_user!

      # POST /api/v1/users/confirmation { confirmation_token } — from the
      # link in UserMailer#confirmation_email. Only confirms; the user then
      # signs in normally.
      def create
        user = User.confirm_by_token(params[:confirmation_token].to_s)

        if user.errors.empty?
          render json: { data: { email: user.email, confirmed: true } }, status: :ok
        elsif user.persisted? && user.confirmed?
          render json: { data: { email: user.email, confirmed: true, already_confirmed: true } }, status: :ok
        else
          render json: { success: false, message: "This confirmation link is invalid or has already been used.",
                         code: "invalid_confirmation_token" }, status: :unprocessable_entity
        end
      end

      # POST /api/v1/users/confirmation/resend { email } — capped at
      # User::CONFIRMATION_MAX_RESENDS, each at least
      # User::CONFIRMATION_RESEND_INTERVAL after the previous email. An
      # unknown or already-confirmed email gets the same generic success
      # so this can't be used to probe which addresses have accounts.
      def resend
        user = User.find_by(email: params[:email].to_s.strip.downcase)
        return render json: { data: { sent: true } }, status: :ok if user.nil? || user.confirmed?

        user.with_lock do
          if user.resends_remaining.zero?
            return render_resend_refused(user, "You've used all your resends. Please contact support to confirm your account.",
                                         code: "resend_limit_reached")
          end
          if user.next_confirmation_resend_at&.future?
            return render_resend_refused(user, "Please wait a few minutes before requesting another email.",
                                         code: "resend_too_soon")
          end

          user.send_confirmation_instructions
          # Devise reuses the existing token on a resend and leaves
          # confirmation_sent_at alone, so the 5-minute wait is restarted
          # here, alongside counting the resend.
          user.update_columns(confirmation_resend_count: user.confirmation_resend_count + 1,
                              confirmation_sent_at: Time.current)
        end

        render json: { data: resend_status(user).merge(sent: true) }, status: :ok
      end

      # POST /api/v1/users/confirmation/change_email { email, password, new_email }
      # — corrects a mistyped sign-up address, so a typo can't lock anyone out
      # once the resends are used up. The password stands in for a session
      # (they can't sign in yet). The old address's link stops working.
      def change_email
        user = User.find_by(email: params[:email].to_s.strip.downcase)
        unless user && !user.confirmed? && user.valid_password?(params[:password].to_s)
          return render_error(message: "That email and password don't match an unconfirmed account.", status: :unauthorized)
        end
        if user.confirmation_sent_at && user.confirmation_sent_at > User::CONFIRMATION_EMAIL_CHANGE_INTERVAL.ago
          return render_error(message: "Please wait a minute before changing your email.", status: :too_many_requests)
        end

        new_email = params[:new_email].to_s.strip.downcase
        return render_error(message: "Enter a valid email address.") unless new_email.match?(URI::MailTo::EMAIL_REGEXP)

        user.with_lock do
          user.update!(email: new_email, uid: new_email, confirmation_token: nil)
          user.send_confirmation_instructions
          user.update_columns(confirmation_resend_count: 0, confirmation_sent_at: Time.current)
        end
        render json: { data: resend_status(user).merge(email: user.email) }, status: :ok
      end

      private

      def render_resend_refused(user, message, code:)
        render json: { success: false, message: message, code: code, data: resend_status(user) },
               status: :too_many_requests
      end

      def resend_status(user)
        { resends_remaining: user.resends_remaining, next_resend_at: user.next_confirmation_resend_at&.iso8601 }
      end
    end
  end
end
