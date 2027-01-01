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

    # Facebook's "redirect_uri mismatch" subcode for code exchanges.
    REDIRECT_MISMATCH_SUBCODE = 36_008

    # Pass access_token (preferred: the popup's user token, no redirect_uri
    # involved) or code (legacy code flow).
    def self.call(user:, organization:, waba_id:, phone_number_id:, code: nil, access_token: nil, name: nil)
      new(
        user: user, organization: organization,
        code: code, access_token: access_token, waba_id: waba_id,
        phone_number_id: phone_number_id, name: name
      ).call
    end

    def initialize(user:, organization:, waba_id:, phone_number_id:, code: nil, access_token: nil, name: nil)
      @user           = user
      @organization   = organization
      @code           = code
      @user_token     = access_token
      @waba_id        = waba_id
      @phone_number_id = phone_number_id
      @name           = name.presence || "WhatsApp Account"
    end

    def call
      token_data = @user_token.present? ? exchange_user_token : exchange_code_for_token
      return Messaging::Result.failure(code: "TOKEN_EXCHANGE_FAILED", message: token_data[:error]) if token_data[:error]

      access_token     = token_data[:access_token]
      expires_in       = token_data[:expires_in]
      token_expires_at = expires_in.present? ? Time.current + expires_in.to_i.seconds : nil

      # The browser normally reports waba_id / phone_number_id from the signup
      # popup; if it couldn't, use the only number the token was granted, and
      # never guess between several (the customer picks one in the app).
      if @waba_id.blank? || @phone_number_id.blank?
        unresolved = resolve_ids(access_token)
        return unresolved if unresolved
      end

      existing = MessagingAccount.find_by(provider: "meta_whatsapp", external_number_id: @phone_number_id)
      return reconnect(existing, access_token, token_expires_at) if existing

      creds_json = credentials_json(access_token)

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

    # Same number connected before: refresh its token instead of tripping the
    # unique index, but never take over another organization's number.
    def reconnect(account, access_token, token_expires_at)
      if account.organization_id != @organization.id
        return Messaging::Result.failure(
          code:    "PHONE_NUMBER_TAKEN",
          message: "This phone number is already connected to another account"
        )
      end

      account.update!(
        credentials:      credentials_json(access_token),
        token_expires_at: token_expires_at,
        status:           "pending",
        last_error:       nil
      )
      check = account.adapter.connection_check
      return check if check.failure?

      subscribe_waba(access_token)
      Messaging::Result.success(account.reload)
    end

    def credentials_json(access_token)
      {
        access_token:        access_token,
        phone_number_id:     @phone_number_id,
        business_account_id: @waba_id,
        app_id:              ENV.fetch("META_APP_ID")
      }.to_json
    end

    # Fills in missing ids from the numbers the token was granted. Returns a
    # failure Result when there is no number, or more than one to choose from.
    def resolve_ids(access_token)
      candidates = Numbers.call(access_token: access_token)
      candidates = candidates.select { |c| c[:waba_id] == @waba_id } if @waba_id.present?
      candidates = candidates.select { |c| c[:phone_number_id] == @phone_number_id } if @phone_number_id.present?

      case candidates.size
      when 0
        Messaging::Result.failure(
          code:    "SIGNUP_INCOMPLETE",
          message: "Could not find a WhatsApp phone number on the account you connected. Finish adding a number in the Meta popup and try again."
        )
      when 1
        @waba_id         = candidates.first[:waba_id]
        @phone_number_id = candidates.first[:phone_number_id]
        nil
      else
        Messaging::Result.failure(
          code:    "CHOOSE_NUMBER",
          message: "Your Facebook account has more than one WhatsApp number. Choose which one to connect.",
          details: { candidates: candidates }
        )
      end
    end

    # Short-lived user token from the popup -> long-lived (~60 day) token.
    def exchange_user_token
      token_request(
        grant_type:        "fb_exchange_token",
        client_id:         ENV.fetch("META_APP_ID"),
        client_secret:     ENV.fetch("META_APP_SECRET"),
        fb_exchange_token: @user_token
      )
    end

    # Exchange the short-lived authorization code for an access token.
    # Codes from the JS SDK are usually exchanged without redirect_uri, but
    # some are bound to the page URL; on a redirect_uri mismatch retry with
    # each configured frontend URL. The app secret is read from ENV only here.
    def exchange_code_for_token
      base = { client_id: ENV.fetch("META_APP_ID"), client_secret: ENV.fetch("META_APP_SECRET"), code: @code }
      result = nil
      [ nil, *redirect_uri_candidates ].each do |redirect_uri|
        result = token_request(redirect_uri ? base.merge(redirect_uri: redirect_uri) : base)
        return result unless result[:subcode] == REDIRECT_MISMATCH_SUBCODE
      end
      result
    rescue KeyError => e
      { error: "Missing configuration: #{e.message}" }
    end

    def redirect_uri_candidates
      %w[FRONTEND_DOMAIN FRONTEND_URL].filter_map { |k| ENV.fetch(k, nil).presence&.delete("'\"") }
        .flat_map { |u| [ u, u.end_with?("/") ? u.chomp("/") : "#{u}/" ] }
        .uniq
    end

    def token_request(params)
      uri = URI(TOKEN_EXCHANGE_URL)
      uri.query = URI.encode_www_form(params)
      req = Net::HTTP::Get.new(uri)
      req["Accept"] = "application/json"
      body = JSON.parse(perform_http(uri, req).body)

      if body["error"]
        Rails.logger.warn("[EmbeddedSignup] token exchange error=#{body['error'].inspect} redirect_uri=#{params[:redirect_uri].inspect}")
        return { error: body.dig("error", "message") || "Token exchange failed", subcode: body.dig("error", "error_subcode") }
      end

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
