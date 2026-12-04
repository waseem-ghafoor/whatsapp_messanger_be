require "net/http"
require "json"

module Messaging
  module MetaConnect
    # Minimal Graph API client used by the one-click (Facebook Login) connect
    # flow. Raises the same Messaging::* error classes as the provider clients.
    class Graph
      BASE            = "https://graph.facebook.com".freeze
      CONNECT_TIMEOUT = 5
      READ_TIMEOUT    = 10

      def get(path, params = {}, token: nil)
        uri = build_uri(path, params)
        req = Net::HTTP::Get.new(uri)
        request(uri, req, token)
      end

      def post(path, params = {}, token: nil)
        uri = build_uri(path)
        req = Net::HTTP::Post.new(uri)
        req.set_form_data(params.transform_values(&:to_s))
        request(uri, req, token)
      end

      # Short-lived code (from the Facebook JS SDK popup) -> user access token.
      # The app secret is only ever read here, server-side.
      # redirect_uri comes from FRONTEND_DOMAIN in .env and must match the one
      # Meta saw at login; it is left out when FRONTEND_DOMAIN is not set.
      def exchange_code(code)
        params = { client_id: app_id, client_secret: app_secret, code: code }
        params[:redirect_uri] = redirect_uri if redirect_uri
        get("/oauth/access_token", params)
      end

      # Short-lived user token -> long-lived (~60 day) user token. Page tokens
      # derived from a long-lived user token do not expire.
      def exchange_for_long_lived(user_token)
        get("/oauth/access_token",
            { grant_type: "fb_exchange_token", client_id: app_id,
              client_secret: app_secret, fb_exchange_token: user_token })
      end

      def app_id
        ENV.fetch("META_APP_ID")
      end

      private

      # Not sent in development: the JS SDK login there uses Meta's own redirect.
      def redirect_uri
        return nil if Rails.env.development?

        ENV.fetch("FRONTEND_DOMAIN", nil).presence
      end

      def app_secret
        ENV.fetch("META_APP_SECRET")
      end

      def api_version
        ENV.fetch("META_GRAPH_API_VERSION", "v19.0")
      end

      def build_uri(path, params = {})
        uri = URI("#{BASE}/#{api_version}#{path}")
        return uri if params.empty?

        # redirect_uri goes out unencoded (http://localhost:5173/, not http%3A%2F%2F...).
        # ":" and "/" are legal in a query string; it is appended last, as-is.
        query = URI.encode_www_form(params.except(:redirect_uri))
        query += "&redirect_uri=#{params[:redirect_uri]}" if params[:redirect_uri]
        uri.query = query
        uri
      end

      def request(uri, req, token)
        req["Authorization"] = "Bearer #{token}" if token
        req["Accept"]        = "application/json"

        http = Net::HTTP.new(uri.host, uri.port)
        http.use_ssl      = true
        http.open_timeout = CONNECT_TIMEOUT
        http.read_timeout = READ_TIMEOUT
        log_request(uri, req, token)
        resp = http.request(req)
        Rails.logger.info("[MetaConnect::Graph] <-- HTTP #{resp.code} #{mask(resp.body.to_s).truncate(2000)}")
        parse(resp)
      rescue Net::OpenTimeout, Net::ReadTimeout
        raise Messaging::TransientError, "Meta API timed out"
      rescue EOFError, Errno::ECONNRESET
        raise Messaging::TransientError, "Meta API connection reset"
      end

      # Secrets and tokens are masked; codes are shortened. Never log them whole.
      SENSITIVE = /((?:client_secret|access_token|fb_exchange_token|code)=|"(?:access_token|client_secret)"\s*:\s*")([^&"\s]+)/

      def log_request(uri, req, token)
        line = "[MetaConnect::Graph] --> #{req.method} #{uri.scheme}://#{uri.host}#{mask(uri.request_uri)}"
        line += " body=#{mask(req.body)}" if req.body.present?
        line += " Authorization=Bearer #{shorten(token)}" if token
        Rails.logger.info(line)
      end

      def mask(text)
        text.to_s.gsub(SENSITIVE) do
          key, value = Regexp.last_match(1), Regexp.last_match(2)
          key.include?("client_secret") ? "#{key}[FILTERED]" : "#{key}#{shorten(value)}"
        end
      end

      def shorten(value)
        v = value.to_s
        v.length > 10 ? "#{v[0, 6]}...[#{v.length} chars]" : "[FILTERED]"
      end

      def parse(resp)
        body = JSON.parse(resp.body.to_s)
        return body if resp.is_a?(Net::HTTPSuccess)

        err    = body["error"] || {}
        detail = err["message"].presence || "Meta API error (HTTP #{resp.code})"
        # Never log the request URI: token exchanges carry client_secret in the query.
        Rails.logger.error(
          "[MetaConnect::Graph] HTTP #{resp.code} type=#{err['type']} code=#{err['code']} " \
          "subcode=#{err['error_subcode']} fbtrace_id=#{err['fbtrace_id']} message=#{detail}"
        )
        if resp.code.to_i == 401 || err["code"].to_i == 190
          raise Messaging::AuthenticationError, detail
        elsif resp.code.to_i >= 500
          raise Messaging::TransientError, detail
        else
          raise Messaging::PermanentError, detail
        end
      rescue JSON::ParserError
        raise Messaging::TransientError, "Meta API returned malformed JSON (HTTP #{resp.code})"
      end
    end
  end
end
