DeviseTokenAuth.setup do |config|
  # Keep token headers stable to match API expectations.
  config.change_headers_on_each_request = false
  # Required by devise_token_auth's sign-up once User is :confirmable, but
  # never used: the confirmation email links to the frontend's
  # /confirm-email page itself (see UserMailer#confirmation_email).
  config.default_confirm_success_url = "#{ENV.fetch('FRONTEND_URL', 'http://localhost:5173').chomp('/')}/sign_in"
  config.default_password_reset_url = "#{ENV.fetch('FRONTEND_URL', 'http://localhost:5173').chomp('/')}/reset-password"
end
