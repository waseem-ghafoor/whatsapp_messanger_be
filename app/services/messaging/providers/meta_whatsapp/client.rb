require "net/http"
require "json"

module Messaging
  module Providers
    module MetaWhatsapp
      class Client
        CONNECT_TIMEOUT     = 5
        READ_TIMEOUT        = 10
        UPLOAD_READ_TIMEOUT = 60

        def initialize(credentials)
          @creds = credentials
          @base  = URI("https://graph.facebook.com/#{api_version}")
        end

        # ── Messaging ──────────────────────────────────────────────────────────

        def send_text(to:, body:)
          payload = {
            messaging_product: "whatsapp",
            recipient_type:    "individual",
            to:                to,
            type:              "text",
            text:              { preview_url: false, body: body }
          }
          post("/#{@creds.phone_number_id}/messages", payload)
        end

        def phone_number
          get("/#{@creds.phone_number_id}",
              fields: "verified_name,display_phone_number,quality_rating,platform_type,status,is_on_biz_app")
        end

        def business_account
          get("/#{@creds.business_account_id}")
        end

        def business_profile_picture_url
          resp = get("/#{@creds.phone_number_id}/whatsapp_business_profile", fields: "profile_picture_url")
          Array(resp["data"]).first&.dig("profile_picture_url")
        end

        def fetch_media_metadata(media_id)
          get("/#{media_id}", fields: "url,mime_type,sha256,file_size,messaging_product")
        end

        def download_media_bytes(url)
          uri = URI(url)
          req = Net::HTTP::Get.new(uri)
          req["Authorization"] = "Bearer #{@creds.access_token}"

          http = Net::HTTP.new(uri.host, uri.port)
          http.use_ssl      = true
          http.open_timeout = CONNECT_TIMEOUT
          http.read_timeout = READ_TIMEOUT

          resp = http.request(req)
          raise Messaging::TransientError, "Media download failed: HTTP #{resp.code}" unless resp.is_a?(Net::HTTPSuccess)

          resp.body
        rescue Net::OpenTimeout, Net::ReadTimeout
          raise Messaging::TransientError, "Meta media download timed out"
        rescue EOFError, Errno::ECONNRESET
          raise Messaging::TransientError, "Meta media download connection reset"
        end

        # Upload a local file to Meta for a *conversation* message; returns { "id" => media_id }.
        def upload_media(io:, filename:, content_type:)
          uri = URI("#{@base}/#{@creds.phone_number_id}/media")
          req = Net::HTTP::Post.new(uri)
          req["Authorization"] = "Bearer #{@creds.access_token}"
          req["Accept"]        = "application/json"
          req.set_form(
            [
              [ "messaging_product", "whatsapp" ],
              [ "type", content_type ],
              [ "file", io, { filename: filename, content_type: content_type } ]
            ],
            "multipart/form-data"
          )
          perform(uri, req, read_timeout: UPLOAD_READ_TIMEOUT)
        end

        def send_media(to:, type:, url: nil, media_id: nil, caption: nil, filename: nil)
          media_payload = {}
          media_payload["id"]       = media_id if media_id
          media_payload["link"]     = url       if url && !media_id
          media_payload["caption"]  = caption   if caption.present?
          media_payload["filename"] = filename  if filename.present? && type.to_s == "document"

          payload = {
            messaging_product: "whatsapp",
            recipient_type:    "individual",
            to:                to,
            type:              type.to_s,
            type.to_s =>       media_payload
          }
          post("/#{@creds.phone_number_id}/messages", payload)
        end

        def send_template(to:, name:, language:, components: [])
          payload = {
            messaging_product: "whatsapp",
            recipient_type:    "individual",
            to:                to,
            type:              "template",
            template:          {
              name:       name,
              language:   { code: language },
              components: components
            }
          }
          post("/#{@creds.phone_number_id}/messages", payload)
        end

        def send_interactive(to:, interactive:)
          payload = {
            messaging_product: "whatsapp",
            recipient_type:    "individual",
            to:                to,
            type:              "interactive",
            interactive:       interactive
          }
          post("/#{@creds.phone_number_id}/messages", payload)
        end

        # ── Template management ────────────────────────────────────────────────

        # Create a new message template in the WABA.
        # Returns { "id" => provider_id, "status" => "PENDING", "category" => "..." }
        def create_template(waba_id, payload)
          post("/#{waba_id}/message_templates", payload)
        end

        # Edit an existing approved/rejected template (Meta limits: 1/24 h, 10/30 days).
        # Returns { "success" => true }
        def edit_template(template_id, payload)
          post("/#{template_id}", payload)
        end

        # List templates for a WABA; supports pagination via cursor.
        # Returns { "data" => [...], "paging" => { "cursors" => {...}, "next" => ... } }
        def list_templates(waba_id, after: nil, limit: 100)
          params = { limit: limit, fields: "id,name,language,status,category,sub_category,components,quality_score,rejection_reason,previous_category,parameter_format" }
          params[:after] = after if after.present?
          get("/#{waba_id}/message_templates", **params)
        end

        # Delete a template by name (all languages). Optionally scoped to hsm_id.
        # Meta returns { "success" => true }
        def delete_template(waba_id, name:, hsm_id: nil)
          params = { name: name }
          params[:hsm_id] = hsm_id if hsm_id.present?
          uri = URI("#{@base}/#{waba_id}/message_templates")
          uri.query = URI.encode_www_form(params)

          req = Net::HTTP::Delete.new(uri)
          req["Authorization"] = "Bearer #{@creds.access_token}"
          req["Accept"]        = "application/json"
          perform(uri, req)
        end

        # Upload template header media via Meta's Resumable Upload API.
        # Supported: image (jpg/png ≤5 MB), video (mp4 ≤16 MB), document (pdf ≤100 MB).
        # Returns { "h" => header_handle } — use the handle in component examples only.
        def upload_template_media(app_id:, io:, filename:, content_type:, file_length:)
          # Step 1 — start upload session
          session_resp = post(
            "/#{app_id}/uploads",
            {
              file_name:   filename,
              file_length: file_length,
              file_type:   content_type,
              access_token: @creds.access_token
            }
          )
          upload_session_id = session_resp["id"]
          raise Messaging::PermanentError, "Meta upload session creation failed" unless upload_session_id.present?

          # Step 2 — upload bytes
          uri = URI("https://graph.facebook.com/#{api_version}/#{upload_session_id}")
          req = Net::HTTP::Post.new(uri)
          req["Authorization"]  = "OAuth #{@creds.access_token}"
          req["Content-Type"]   = content_type
          req["file_offset"]    = "0"
          req.body = io.read

          result = perform(uri, req, read_timeout: UPLOAD_READ_TIMEOUT)
          handle = result["h"]
          raise Messaging::PermanentError, "Meta upload did not return a handle" unless handle.present?

          handle
        end

        private

        def api_version
          ENV.fetch("META_GRAPH_API_VERSION")
        end

        def get(path, **query_params)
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
          raise Messaging::TransientError, "Meta API timed out"
        rescue EOFError, Errno::ECONNRESET
          raise Messaging::TransientError, "Meta API connection reset"
        end

        def parse_response(resp)
          body = begin
            JSON.parse(resp.body)
          rescue JSON::ParserError
            raise Messaging::TransientError, "Meta API returned malformed JSON (HTTP #{resp.code})"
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
          when code == 131_026 || code == 131_047 || msg.include?("Invalid parameter")
            raise Messaging::InvalidRecipientError, detail
          when code == 4 || code == 80_007 || code == 613
            raise Messaging::RateLimitedError, detail
          when code == 2_388_023
            raise Messaging::PermanentError, "Template name '#{msg}' is blocked for 30 days after deletion. #{detail}"
          when code == 2_388_024
            raise Messaging::PermanentError, "Duplicate template content rejected by Meta. #{detail}"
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
