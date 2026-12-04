class UserMailer < ApplicationMailer
  layout "system_mailer"

  # Sent by User#send_devise_notification for a manual sign-up (and each
  # resend). `token` is Devise's raw confirmation token; the frontend's
  # /confirm-email page posts it back to Api::V1::EmailConfirmationsController.
  def confirmation_email(user, token)
    @user = user
    @confirm_url = "#{frontend_url}/confirm-email?token=#{CGI.escape(token)}"
    @preheader = "Confirm your email to activate your PromptInvoice account."

    mail(to: user.email, subject: "Confirm your PromptInvoice account")
  end

  # Sent by User#send_devise_notification for "Forgot password?" (and each
  # resend). The frontend's /reset-password page posts the token back with
  # the new password to Api::V1::PasswordResetsController#update.
  def reset_password_email(user, token)
    @user = user
    @reset_url = "#{frontend_url}/reset-password?token=#{CGI.escape(token)}"
    @expires_in = ActiveSupport::Duration.build(Devise.reset_password_within.to_i).inspect
    @preheader = "Reset the password for your PromptInvoice account."

    mail(to: user.email, subject: "Reset your PromptInvoice password")
  end

  private

  def frontend_url
    ENV.fetch("FRONTEND_URL", "http://localhost:5173").chomp("/")
  end
end
