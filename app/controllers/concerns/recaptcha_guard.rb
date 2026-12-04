# Refuses a public request that doesn't pass reCAPTCHA v3 (see
# Recaptcha::ScoreVerifier), the same way BlockedDomainGuard refuses a domain:
#   return if recaptcha_failed?("login")
# `action` must match what the frontend passed to recaptchaToken.
module RecaptchaGuard
  MESSAGE = "We couldn't verify this request. Please refresh the page and try again.".freeze

  private

  def recaptcha_failed?(action)
    return false if Recaptcha::ScoreVerifier.passed?(params[:recaptcha_token], action: action, ip: request.remote_ip)

    render json: { success: false, code: "recaptcha_failed", message: MESSAGE, errors: [ MESSAGE ] }, status: :unprocessable_entity
    true
  end
end
