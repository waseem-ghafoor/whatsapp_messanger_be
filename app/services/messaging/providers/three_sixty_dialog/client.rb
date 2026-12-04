require "net/http"
require "json"

module Messaging
  module Providers
    module ThreeSixtyDialog
      # HTTP client for the 360dialog Cloud API (WABA v2).
      # Docs: https://docs.360dialog.com/whatsapp-api/whatsapp-api/messaging
      class Client
        BASE_URL        = "https://waba-v2.360dialog.io".freeze
        CONNECT_TIMEOUT = 5
        READ_TIMEOUT    = 10

        def initialize(credentials)
          @creds = credentials
          @base  = URI(BASE_URL)
        end

        # Send a plain-text message.
        # Returns parsed JSON body on success; raises Messaging::Error subclass on failure.
        def send_text(to:, body:)
          payload = {
            messaging_product: "whatsapp",
            recipient_type:    "individual",
            to:                to,
            type:              "text",
            text:              { preview_url: false, body: body }
          }
          post("/v1/messages", payload)
        end

        # Retrieve phone-number details for the configured number.
        def phone_number
          get("/v1/configs/account")
        end

        private

        def get(path)
          uri = URI("#{@base}#{path}")
          req = Net::HTTP::Get.new(uri)
          req["D360-Api-Key"] = @creds.api_key
          req["Accept"]       = "application/json"
          perform(uri, req)
        end

        def post(path, body)
          uri = URI("#{@base}#{path}")
          req = Net::HTTP::Post.new(uri)
          req["D360-Api-Key"]  = @creds.api_key
          req["Content-Type"]  = "application/json"
          req["Accept"]        = "application/json"
          req.body = body.to_json
          perform(uri, req)
        end

        def perform(uri, req)
          http              = Net::HTTP.new(uri.host, uri.port)
          http.use_ssl      = true
          http.open_timeout = CONNECT_TIMEOUT
          http.read_timeout = READ_TIMEOUT

          resp = http.request(req)
          parse_response(resp)
        rescue Net::OpenTimeout, Net::ReadTimeout
          raise Messaging::TransientError, "360dialog API timed out"
        rescue EOFError, Errno::ECONNRESET
          raise Messaging::TransientError, "360dialog API connection reset"
        end

        def parse_response(resp)
          body = begin
            JSON.parse(resp.body)
          rescue JSON::ParserError
            raise Messaging::TransientError, "360dialog API returned malformed JSON (HTTP #{resp.code})"
          end

          return body if resp.is_a?(Net::HTTPSuccess)

          raise_error_from(body, resp.code)
        end

        def raise_error_from(body, http_code)
          err  = body.dig("meta") || body.dig("error") || {}
          msg  = err["developer_message"] || err["message"] || "Unknown error"
          code = err["http_code"].to_i

          case
          when http_code.to_i == 401 || code == 401
            raise Messaging::AuthenticationError, msg
          when http_code.to_i == 429 || code == 429
            raise Messaging::RateLimitedError, msg
          when http_code.to_i >= 500
            raise Messaging::TransientError, msg
          else
            raise Messaging::PermanentError, msg
          end
        end
      end
    end
  end
end
