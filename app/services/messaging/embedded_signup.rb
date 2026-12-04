require "net/http"
require "json"

module Messaging
  # Exchanges a Meta Embedded Signup short-lived code for a long-lived access
  # token (server-side, so the app secret never reaches the browser), then
  # fetches WABA / phone-number metadata and creates a MessagingAccount.
  class EmbeddedSignup
    TOKEN_EXCHANGE_URL = "https://graph.facebook.com/oauth/access_token".freeze
    GRAPH_BASE         = "https://graph.facebook.com".freeze
    HTTP_TIMEOUT       = 10

    def self.call(user:, organization:, code:, waba_id:, phone_number_id:, name: nil)
      new(
        user: user, organization: organization,
        code: code, waba_id: waba_id,
        phone_number_id: phone_number_id, name: name
      ).call
    end

    def initialize(user:, organization:, code:, waba_id:, phone_number_id:, name: nil)
      @user           = user
      @organization   = organization
      @code           = code
      @waba_id        = waba_id
      @phone_number_id = phone_number_id
      @name           = name.presence || "WhatsApp Account"
    end

    def call
      token_data = exchange_code_for_token
      return Messaging::Result.failure(code: "TOKEN_EXCHANGE_FAILED", message: token_data[:error]) if token_data[:error]

      access_token     = token_data[:access_token]
      expires_in       = token_data[:expires_in]
      token_expires_at = expires_in.present? ? Time.current + expires_in.to_i.seconds : nil

      creds_json = {
        access_token:        access_token,
        phone_number_id:     @phone_number_id,
        business_account_id: @waba_id,
        app_id:              ENV.fetch("META_APP_ID")
      }.to_json

      account = MessagingAccount.new(
        user:               @user,
        organization:       @organization,
        channel:            "whatsapp",
        provider:           "meta_whatsapp",
        name:               @name,
        credentials:        creds_json,
        external_number_id:  @phone_number_id,
        external_account_id: @waba_id,
        external_app_id:     ENV.fetch("META_APP_ID"),
        status:              "pending",
        webhook_status:      "unverified",
        token_expires_at:    token_expires_at
      )

      unless account.save
        return Messaging::Result.failure(
          code:    "VALIDATION_FAILED",
          message: "Account could not be saved",
          details: account.errors.to_hash
        )
      end

      adapter = Messaging::Registry.for("meta_whatsapp").tap { |a| a.account = account }
      check   = adapter.connection_check
      return check if check.failure?

      register_phone_number(access_token)
      subscribe_waba(access_token)

      Messaging::Result.success(account.reload)
    rescue ActiveRecord::RecordNotUnique
      Messaging::Result.failure(
        code:    "PHONE_NUMBER_TAKEN",
        message: "This phone number is already connected to another account"
      )
    end

    private

    # Exchange the short-lived authorization code for a long-lived access token.
    # The app secret is read from ENV only here — it never touches the browser.
    def exchange_code_for_token
      uri = URI(TOKEN_EXCHANGE_URL)
      uri.query = URI.encode_www_form(
        client_id:     ENV.fetch("META_APP_ID"),
        client_secret: ENV.fetch("META_APP_SECRET"),
        code:          @code
      )

      req        = Net::HTTP::Get.new(uri)
      req["Accept"] = "application/json"
      resp       = perform_http(uri, req)
      body       = JSON.parse(resp.body)

      return { error: body.dig("error", "message") || "Token exchange failed" } if body["error"]

      { access_token: body["access_token"], expires_in: body["expires_in"] }
    rescue JSON::ParserError
      { error: "Token exchange returned malformed JSON" }
    rescue Net::OpenTimeout, Net::ReadTimeout
      { error: "Token exchange timed out" }
    rescue KeyError => e
      { error: "Missing configuration: #{e.message}" }
    end

    # Register the phone number for Cloud API messaging (best-effort).
    def register_phone_number(access_token)
      uri = URI("#{GRAPH_BASE}/#{api_version}/#{@phone_number_id}/register")
      req = Net::HTTP::Post.new(uri)
      req["Authorization"] = "Bearer #{access_token}"
      req["Content-Type"]  = "application/json"
      req.body = { messaging_product: "whatsapp", pin: "000000" }.to_json
      perform_http(uri, req)
    rescue StandardError
      # Non-fatal — the phone may already be registered or require a real PIN.
    end

    # Subscribe the app to the WABA's messages webhook (best-effort).
    def subscribe_waba(access_token)
      uri = URI("#{GRAPH_BASE}/#{api_version}/#{@waba_id}/subscribed_apps")
      req = Net::HTTP::Post.new(uri)
      req["Authorization"] = "Bearer #{access_token}"
      req["Content-Type"]  = "application/json"
      req.body = {}.to_json
      perform_http(uri, req)
    rescue StandardError
      # Non-fatal.
    end

    def perform_http(uri, req)
      http              = Net::HTTP.new(uri.host, uri.port)
      http.use_ssl      = true
      http.open_timeout = 5
      http.read_timeout = HTTP_TIMEOUT
      http.request(req)
    end

    def api_version
      ENV.fetch("META_GRAPH_API_VERSION")
    end
  end
end
