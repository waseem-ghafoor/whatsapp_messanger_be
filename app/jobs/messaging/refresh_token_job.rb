require "net/http"
require "json"

module Messaging
  # Refreshes a Meta long-lived access token before it expires.
  # Schedule this job ≥24 h before token_expires_at for each MessagingAccount.
  class RefreshTokenJob < ApplicationJob
    queue_as :default

    def perform(account_id)
      account = MessagingAccount.find_by(id: account_id)
      return unless account&.meta_whatsapp?

      creds = Messaging::Providers::MetaWhatsapp::Credentials.from_json(account.credentials)
      return unless creds.access_token.present?

      result = refresh_token(creds.access_token)

      if result[:error]
        account.update!(status: :error, last_error: "Token refresh failed: #{result[:error]}".truncate(255))
        return
      end

      new_creds = {
        access_token:        result[:access_token],
        phone_number_id:     creds.phone_number_id,
        business_account_id: creds.business_account_id,
        app_id:              creds.app_id
      }.to_json

      expires_at = result[:expires_in].present? ? Time.current + result[:expires_in].to_i.seconds : nil

      account.update!(credentials: new_creds, token_expires_at: expires_at)
    end

    private

    def refresh_token(current_token)
      uri = URI("https://graph.facebook.com/oauth/access_token")
      uri.query = URI.encode_www_form(
        grant_type:       "fb_exchange_token",
        client_id:        ENV.fetch("META_APP_ID"),
        client_secret:    ENV.fetch("META_APP_SECRET"),
        fb_exchange_token: current_token
      )

      req           = Net::HTTP::Get.new(uri)
      req["Accept"] = "application/json"
      http              = Net::HTTP.new(uri.host, uri.port)
      http.use_ssl      = true
      http.open_timeout = 5
      http.read_timeout = 10
      resp = http.request(req)
      body = JSON.parse(resp.body)

      return { error: body.dig("error", "message") || "Refresh failed" } if body["error"]

      { access_token: body["access_token"], expires_in: body["expires_in"] }
    rescue JSON::ParserError
      { error: "Malformed JSON from token refresh" }
    rescue Net::OpenTimeout, Net::ReadTimeout
      { error: "Token refresh timed out" }
    rescue KeyError => e
      { error: "Missing configuration: #{e.message}" }
    end
  end
end
