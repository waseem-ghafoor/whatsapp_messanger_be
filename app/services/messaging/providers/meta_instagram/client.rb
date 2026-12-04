require "net/http"
require "json"

module Messaging
  module Providers
    module MetaInstagram
      class Client
        CONNECT_TIMEOUT = 5
        READ_TIMEOUT    = 10
        UPLOAD_READ_TIMEOUT = 60

        def initialize(credentials)
          @creds = credentials
          @base  = URI("https://graph.facebook.com/#{api_version}")
        end

        def instagram_account_info
          get("/#{@creds.instagram_account_id}", fields: "id,name,username")
        end

        def profile_picture_url
          get("/#{@creds.instagram_account_id}", fields: "profile_picture_url")["profile_picture_url"]
        end

        # Profile of an Instagram user who messaged the account, by IGSID.
        # Needs the instagram_manage_messages permission on the page token.
        def user_profile(igsid)
          get("/#{igsid}", fields: "name,username,profile_pic")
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
            type:    attachment_type(type),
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

        # Uploads a local file to Meta (Attachment Upload API) and returns its
        # attachment_id, so the file need not be reachable at a public URL.
        def upload_attachment(type:, io:, filename:, content_type:)
          message = { attachment: { type: attachment_type(type), payload: { is_reusable: false } } }
          uri = URI("#{@base}/#{@creds.page_id}/message_attachments")
          req = Net::HTTP::Post.new(uri)
          req["Authorization"] = "Bearer #{@creds.access_token}"
          req["Accept"]        = "application/json"
          req.set_form(
            [
              [ "platform", "instagram" ],
              [ "message", message.to_json ],
              [ "filedata", io, { filename: filename, content_type: content_type } ]
            ],
            "multipart/form-data"
          )
          resp = perform(uri, req, read_timeout: UPLOAD_READ_TIMEOUT)
          resp["attachment_id"] or raise Messaging::PermanentError, "Instagram upload returned no attachment_id"
        end

        def send_attachment_id(to:, type:, attachment_id:)
          post("/#{@creds.page_id}/messages", {
            recipient:      { id: to },
            message:        { attachment: { type: attachment_type(type), payload: { attachment_id: attachment_id } } },
            messaging_type: "RESPONSE"
          })
        end

        private

        # Instagram has no "document" attachment type; it calls it "file".
        def attachment_type(type)
          type.to_s == "document" ? "file" : type.to_s
        end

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
