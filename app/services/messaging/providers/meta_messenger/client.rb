require "net/http"
require "json"

module Messaging
  module Providers
    module MetaMessenger
      class Client
        CONNECT_TIMEOUT = 5
        READ_TIMEOUT    = 10
        UPLOAD_READ_TIMEOUT = 60
        # Messenger has no "document" attachment type; it calls it "file".
        ATTACHMENT_TYPES = { "document" => "file" }.freeze

        def initialize(credentials)
          @creds = credentials
          @base  = URI("https://graph.facebook.com/#{api_version}")
        end

        def page_info
          get("/#{@creds.page_id}", fields: "id,name")
        end

        # Needs the app's "Business Asset User Profile Access" permission.
        def page_picture_url
          get("/#{@creds.page_id}", fields: "picture.type(large)").dig("picture", "data", "url")
        end

        def user_profile(psid)
          get("/#{psid}", fields: "name,first_name,last_name,profile_pic")
        end

        def send_text(to:, body:)
          post("/#{@creds.page_id}/messages", {
            recipient: { id: to },
            message:   { text: body },
            messaging_type: "RESPONSE"
          })
        end

        def send_media(to:, type:, url:, caption: nil)
          attachment = {
            type:    ATTACHMENT_TYPES.fetch(type.to_s, type.to_s),
            payload: { url: url, is_reusable: false }
          }
          message = { attachment: attachment }
          message[:text] = caption if caption.present? && type.to_s == "image"

          post("/#{@creds.page_id}/messages", {
            recipient:      { id: to },
            message:        message,
            messaging_type: "RESPONSE"
          })
        end

        # Send a local file as the attachment (multipart "filedata").
        def send_media_file(to:, type:, io:, filename:, content_type:)
          message = {
            attachment: {
              type:    ATTACHMENT_TYPES.fetch(type.to_s, type.to_s),
              payload: { is_reusable: false }
            }
          }
          uri = URI("#{@base}/#{@creds.page_id}/messages")
          req = Net::HTTP::Post.new(uri)
          req["Authorization"] = "Bearer #{@creds.access_token}"
          req["Accept"]        = "application/json"
          req.set_form(
            [
              [ "recipient", { id: to }.to_json ],
              [ "message", message.to_json ],
              [ "messaging_type", "RESPONSE" ],
              [ "filedata", io, { filename: filename, content_type: content_type } ]
            ],
            "multipart/form-data"
          )
          perform(uri, req, read_timeout: UPLOAD_READ_TIMEOUT)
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

        def perform(uri, req, read_timeout: READ_TIMEOUT)
          http = Net::HTTP.new(uri.host, uri.port)
          http.use_ssl      = true
          http.open_timeout = CONNECT_TIMEOUT
          http.read_timeout = read_timeout

          resp = http.request(req)
          parse_response(resp)
        rescue Net::OpenTimeout, Net::ReadTimeout
          raise Messaging::TransientError, "Meta Messenger API timed out"
        rescue EOFError, Errno::ECONNRESET
          raise Messaging::TransientError, "Meta Messenger API connection reset"
        end

        def parse_response(resp)
          body = begin
            JSON.parse(resp.body)
          rescue JSON::ParserError
            raise Messaging::TransientError, "Meta Messenger API returned malformed JSON (HTTP #{resp.code})"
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
