require "net/http"

module Users
  # Verifies a Google Identity Services ID token (the `credential` the
  # "Sign in with Google" button hands the frontend) with Google's tokeninfo
  # endpoint, which checks the signature and expiry for us. We then confirm
  # it was issued by Google, for OUR sign-in client (.client_id), for a
  # verified email. Returns the token's claims, or raises InvalidToken.
  class GoogleIdTokenVerifier
    class InvalidToken < StandardError; end

    TOKENINFO_URL = "https://oauth2.googleapis.com/tokeninfo".freeze
    ISSUERS = %w[accounts.google.com https://accounts.google.com].freeze

    def self.call(id_token)
      new(id_token).call
    end

    # The OAuth client behind the sign-in / sign-up pages' Google button:
    # GOOGLE_AUTH_CLIENT_ID, its own client separate from the Gmail
    # integration's GOOGLE_CONSUMER_KEY — falling back to that one while
    # GOOGLE_AUTH_CLIENT_ID isn't set. nil = Google sign-in not configured.
    #
    # (GOOGLE_AUTH_CLIENT_SECRET sits next to it in .env for completeness,
    # but this flow never needs it: the button returns an ID token that's
    # verified against the client *id* only.)
    def self.client_id
      ENV["GOOGLE_AUTH_CLIENT_ID"].presence || ENV["GOOGLE_CONSUMER_KEY"].presence
    end

    def initialize(id_token)
      @id_token = id_token.to_s
    end

    def call
      raise InvalidToken, "Missing Google credential." if @id_token.blank?

      claims = fetch_claims
      raise InvalidToken, "This Google sign-in wasn't issued for PromptInvoice." unless claims["aud"] == client_id
      raise InvalidToken, "Invalid Google sign-in." unless ISSUERS.include?(claims["iss"])
      raise InvalidToken, "Your Google email address isn't verified." unless claims["email_verified"].to_s == "true"
      raise InvalidToken, "Google didn't share an email address." if claims["email"].blank?

      claims
    end

    private

    def fetch_claims
      uri = URI(TOKENINFO_URL)
      uri.query = URI.encode_www_form(id_token: @id_token)
      response = Net::HTTP.start(uri.host, uri.port, use_ssl: true, open_timeout: 5, read_timeout: 5) { |http| http.get(uri.request_uri) }
      raise InvalidToken, "Google sign-in expired or is invalid — please try again." unless response.is_a?(Net::HTTPSuccess)

      JSON.parse(response.body)
    rescue JSON::ParserError, Net::OpenTimeout, Net::ReadTimeout, SocketError, Errno::ECONNREFUSED
      raise InvalidToken, "Couldn't reach Google to verify the sign-in — please try again."
    end

    def client_id
      self.class.client_id || raise(InvalidToken, "Google sign-in isn't configured.")
    end
  end
end
