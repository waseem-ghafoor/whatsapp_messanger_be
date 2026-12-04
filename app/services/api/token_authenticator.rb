module Api
  # Authenticates an Open API request by looking up the token digest.
  # Returns a Result-like struct so the controller keeps zero auth logic.
  class TokenAuthenticator
    Result = Data.define(:ok, :token, :code)

    def self.call(authorization_header)
      new(authorization_header).call
    end

    def initialize(header)
      @header = header.to_s
    end

    def call
      raw = extract_raw_token
      return failure(:INVALID_TOKEN) if raw.nil?

      token = ApiToken.authenticate(raw)
      return failure(:INVALID_TOKEN) if token.nil?

      unless token.active?
        return failure(:TOKEN_REVOKED)
      end

      unless token.api_application.active?
        return failure(:TOKEN_REVOKED)
      end

      token.touch_last_used!

      Result.new(ok: true, token: token, code: nil)
    end

    private

    def extract_raw_token
      return nil unless @header.start_with?("Bearer ")
      value = @header.sub(/\ABearer\s+/, "")
      value.present? ? value : nil
    end

    def failure(code)
      Result.new(ok: false, token: nil, code: code)
    end
  end
end
