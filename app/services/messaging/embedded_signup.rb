require "net/http"
require "json"

module Messaging
  # Exchanges a Meta Embedded Signup short-lived code for a long-lived access
  # token (server-side, so the app secret never reaches the browser), then
  # fetches WABA / phone-number metadata and creates a MessagingAccount.
  class EmbeddedSignup
    TOKEN_EXCHANGE_URL = "https://graph.facebook.com/oauth/access_token".freeze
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

      activate(account, access_token)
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
      activate(account, access_token)
    end

    # Turns on message delivery, then checks that Meta agrees it is on.
    def activate(account, access_token)
      number     = phone_number_state(access_token)
      on_cloud   = number["platform_type"] == "CLOUD_API"
      on_phone   = number["is_on_biz_app"]
      with_phone = on_cloud && on_phone

      # Never register a number that is in use in the phone app: Meta has
      # already registered a shared one, and for any other it could cut the phone off.
      register_phone_number(access_token) unless on_phone || (on_cloud && number["status"] == "CONNECTED")
      subscribe_error = subscribe_waba(access_token)

      check = account.adapter.connection_check
      return check if check.failure?

      if subscribe_error
        account.update!(webhook_status: :failing, last_error: "Webhook subscription failed: #{subscribe_error}".truncate(255))
      end
      request_phone_app_sync(access_token) if with_phone
      Messaging::Result.success(account.reload)
    end

    def phone_number_state(access_token)
      Graph.get("/#{@phone_number_id}", { fields: "platform_type,status,is_on_biz_app" }, access_token)
    rescue StandardError => e
      Rails.logger.warn("[EmbeddedSignup] number state raised #{e.class}: #{e.message}")
      {}
    end

    # Asks for the phone's contacts and chat history, which then arrive as
    # webhooks. Meta allows each once, within 24 hours of connecting.
    def request_phone_app_sync(access_token)
      %w[smb_app_state_sync history].each do |type|
        post_to_meta("/#{@phone_number_id}/smb_app_data", { messaging_product: "whatsapp", sync_type: type }, access_token)
      end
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

    # Register the phone number for Cloud API messaging. A failure is logged;
    # the connection check then reports it if the number can't receive.
    def register_phone_number(access_token)
      post_to_meta("/#{@phone_number_id}/register", { messaging_product: "whatsapp", pin: "000000" }, access_token)
    end

    # Subscribe the app to the WABA's webhooks.
    def subscribe_waba(access_token)
      post_to_meta("/#{@waba_id}/subscribed_apps", {}, access_token)
    end

    # Returns Meta's error message, or nil when the call worked.
    def post_to_meta(path, body, access_token)
      response = Graph.post(path, body, access_token)
      return if response["error"].blank?

      Rails.logger.warn("[EmbeddedSignup] POST #{path} #{body[:sync_type]} error=#{response['error'].inspect}")
      Graph.error_message(response, "Meta refused the request.")
    rescue StandardError => e
      Rails.logger.warn("[EmbeddedSignup] POST #{path} raised #{e.class}: #{e.message}")
      "Could not reach Meta."
    end

    def perform_http(uri, req)
      http              = Net::HTTP.new(uri.host, uri.port)
      http.use_ssl      = true
      http.open_timeout = 5
      http.read_timeout = HTTP_TIMEOUT
      http.request(req)
    end
  end
end
