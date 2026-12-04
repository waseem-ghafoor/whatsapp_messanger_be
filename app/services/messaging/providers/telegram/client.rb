module Messaging
  module Providers
    module Telegram
      class Client
        BASE_URL = "https://api.telegram.org".freeze

        def initialize(credentials)
          @credentials = credentials
        end

        def get_me
          get("getMe")
        end

        def send_text(chat_id:, text:)
          post("sendMessage", chat_id: chat_id, text: text)
        end

        def send_photo(chat_id:, photo:, caption: nil)
          body = { chat_id: chat_id, photo: photo }
          body[:caption] = caption if caption.present?
          post("sendPhoto", **body)
        end

        def send_document(chat_id:, document:, caption: nil, filename: nil)
          body = { chat_id: chat_id, document: document }
          body[:caption]  = caption  if caption.present?
          body[:filename] = filename if filename.present?
          post("sendDocument", **body)
        end

        def send_audio(chat_id:, audio:, caption: nil)
          body = { chat_id: chat_id, audio: audio }
          body[:caption] = caption if caption.present?
          post("sendAudio", **body)
        end

        def send_video(chat_id:, video:, caption: nil)
          body = { chat_id: chat_id, video: video }
          body[:caption] = caption if caption.present?
          post("sendVideo", **body)
        end

        def set_webhook(url:, secret_token: nil, allowed_updates: nil)
          body = { url: url }
          body[:secret_token]     = secret_token     if secret_token.present?
          body[:allowed_updates]  = allowed_updates  if allowed_updates.present?
          post("setWebhook", **body)
        end

        def delete_webhook
          post("deleteWebhook")
        end

        def get_file(file_id)
          get("getFile", file_id: file_id)
        end

        def download_file(file_path)
          uri = URI("#{BASE_URL}/file/bot#{@credentials.bot_token}/#{file_path}")
          request = Net::HTTP::Get.new(uri)
          perform_raw(uri, request)
        end

        private

        def get(method, params = {})
          uri = URI("#{BASE_URL}/bot#{@credentials.bot_token}/#{method}")
          uri.query = URI.encode_www_form(params) if params.any?
          request = Net::HTTP::Get.new(uri)
          perform(uri, request)
        end

        def post(method, **params)
          uri = URI("#{BASE_URL}/bot#{@credentials.bot_token}/#{method}")
          request = Net::HTTP::Post.new(uri)
          request["Content-Type"] = "application/json"
          request.body = params.to_json
          perform(uri, request)
        end

        def perform(uri, request)
          response = execute_request(uri, request)
          body = JSON.parse(response.body)

          unless body["ok"]
            raise Messaging::PermanentError, "Telegram API error: #{body['description']} (#{body['error_code']})"
          end

          body["result"]
        end

        def perform_raw(uri, request)
          response = execute_request(uri, request)
          raise Messaging::PermanentError, "Telegram file download failed: HTTP #{response.code}" unless response.is_a?(Net::HTTPSuccess)

          response.body
        end

        def execute_request(uri, request)
          cfg = Rails.application.config.x.messaging
          Net::HTTP.start(uri.host, uri.port,
            use_ssl:       true,
            open_timeout:  cfg.connect_timeout,
            read_timeout:  cfg.read_timeout
          ) { |http| http.request(request) }
        rescue Net::OpenTimeout, Net::ReadTimeout => e
          raise Messaging::TransientError, "Telegram API timeout: #{e.message}"
        rescue SocketError, Errno::ECONNREFUSED => e
          raise Messaging::TransientError, "Telegram API connection error: #{e.message}"
        end
      end
    end
  end
end
