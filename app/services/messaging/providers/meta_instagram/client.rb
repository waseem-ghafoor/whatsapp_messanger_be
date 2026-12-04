require "net/http"
require "json"

module Messaging
  module Providers
    module MetaInstagram
      class Client
        CONNECT_TIMEOUT = 5
        READ_TIMEOUT    = 10

        def initialize(credentials)
          @creds = credentials
          @base  = URI("https://graph.facebook.com/#{api_version}")
        end

        def instagram_account_info
          get("/#{@creds.instagram_account_id}", fields: "id,name,username")
        end

        # Instagram DMs are sent via the page's /messages endpoint using
        # the Instagram-scoped user ID (IGSID) as the recipient.
        def send_text(to:, body:)
          post("/#{@creds.page_id}/messages", {
            recipient:      { id: to },
            message:        { text: body },
            messaging_type: "RESPONSE"
          })
        end

        def send_media(to:, type:, url:, caption: nil)
          attachment = {
            type:    type.to_s,
            payload: { url: url }
          }
          message = { attachment: attachment }
          message[:text] = caption if caption.present?

          post("/#{@creds.page_id}/messages", {
            recipient:      { id: to },
            message:        message,
            messaging_type: "RESPONSE"
          })
        end

        private

        def api_version
          ENV.fetch("META_GRAPH_API_VERSION", "v19.0")
        end

        def get(path, query_params = {})
          uri = URI("#{@base}#{path}")
          uri.query = URI.encode_www_form(query_params) if query_params.any?
          req = Net::HTTP::Get.new(uri)
          req["Authorization"] = "Bearer #{@creds.access_token}"
          req["Accept"]        = "application/json"
          perform(uri, req)
        end

        def post(path, body)
          uri = URI("#{@base}#{path}")
          req = Net::HTTP::Post.new(uri)
          req["Authorization"] = "Bearer #{@creds.access_token}"
          req["Content-Type"]  = "application/json"
          req["Accept"]        = "application/json"
          req.body = body.to_json
          perform(uri, req)
        end

        def perform(uri, req)
          http = Net::HTTP.new(uri.host, uri.port)
          http.use_ssl      = true
          http.open_timeout = CONNECT_TIMEOUT
          http.read_timeout = READ_TIMEOUT

          resp = http.request(req)
          parse_response(resp)
        rescue Net::OpenTimeout, Net::ReadTimeout
          raise Messaging::TransientError, "Meta Instagram API timed out"
        rescue EOFError, Errno::ECONNRESET
          raise Messaging::TransientError, "Meta Instagram API connection reset"
        end

        def parse_response(resp)
          body = begin
            JSON.parse(resp.body)
          rescue JSON::ParserError
            raise Messaging::TransientError, "Meta Instagram API returned malformed JSON (HTTP #{resp.code})"
          end

          return body if resp.is_a?(Net::HTTPSuccess)

          raise_error_from(body, resp.code)
        end

        def raise_error_from(body, http_code)
          err   = body.dig("error") || {}
          code  = err["code"].to_i
          msg   = err["message"].to_s
          trace = err["fbtrace_id"].to_s
          detail = "#{msg} (fbtrace_id: #{trace})"

          case
          when http_code.to_i == 401 || code == 190
            raise Messaging::AuthenticationError, detail
          when code == 4 || code == 613
            raise Messaging::RateLimitedError, detail
          when http_code.to_i >= 500
            raise Messaging::TransientError, detail
          else
            raise Messaging::PermanentError, detail
          end
        end
      end
    end
  end
end
