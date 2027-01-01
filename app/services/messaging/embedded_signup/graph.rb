require "net/http"
require "json"

module Messaging
  class EmbeddedSignup
    # Minimal Graph API client for the signup helpers. Returns the parsed body;
    # Meta reports failures in body["error"], which callers turn into messages.
    module Graph
      BASE = "https://graph.facebook.com".freeze

      module_function

      def get(path, query, token)
        uri = build_uri(path)
        uri.query = URI.encode_www_form(query) if query.any?
        request(uri, Net::HTTP::Get.new(uri), token)
      end

      def post(path, body, token)
        uri = build_uri(path)
        req = Net::HTTP::Post.new(uri)
        req["Content-Type"] = "application/json"
        req.body = body.to_json
        request(uri, req, token)
      end

      # Meta's customer-facing explanation when it has one.
      def error_message(body, fallback)
        err = body["error"]
        return fallback unless err.is_a?(Hash)

        err["error_user_msg"].presence || err["message"].presence || fallback
      end

      def build_uri(path)
        URI("#{BASE}/#{ENV.fetch('META_GRAPH_API_VERSION')}#{path}")
      end

      def request(uri, req, token)
        req["Authorization"] = "Bearer #{token}"
        req["Accept"]        = "application/json"
        http              = Net::HTTP.new(uri.host, uri.port)
        http.use_ssl      = true
        http.open_timeout = 5
        http.read_timeout = EmbeddedSignup::HTTP_TIMEOUT
        JSON.parse(http.request(req).body)
      end
    end
  end
end
