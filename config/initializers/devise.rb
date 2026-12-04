# frozen_string_literal: true

# API-only Devise setup — see devise_token_auth.rb for the token side.
Devise.setup do |config|
  config.mailer_sender = ENV.fetch("DEVISE_MAILER_SENDER") { ENV.fetch("SMTP_FROM", "no-reply@whatsappmessanger.com") }
  config.secret_key = Rails.application.credentials.dig(:devise, :secret_key) || Rails.application.secret_key_base

  require "devise/orm/active_record"

  config.case_insensitive_keys = [ :email ]
  config.strip_whitespace_keys = [ :email ]
  config.skip_session_storage = [ :http_auth, :params_auth ]
  config.stretches = Rails.env.test? ? 1 : 12

  # Confirmable — changing an email doesn't need reconfirming (see UsersController#update).
  config.reconfirmable = false
  config.expire_all_remember_me_on_sign_out = true

  config.password_length = 6..128
  config.email_regexp = /\A[^@\s]+@[^@\s]+\z/

  config.reset_password_within = 6.hours
  config.sign_out_via = :delete

  config.navigational_formats = [ :json ]
end
