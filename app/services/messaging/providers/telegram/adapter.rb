module Messaging
  module Providers
    module Telegram
      class Adapter < Messaging::Providers::BaseAdapter
        def connection_check
          client = Client.new(credentials)
          bot = client.get_me

          account.update!(
            status:                :connected,
            connection_checked_at: Time.current,
            display_name:          bot["username"],
            external_number_id:    bot["id"].to_s,
            phone_number:          "@#{bot['username']}"
          )

          setup_webhook(client) if webhook_host.present?

          Messaging::Result.success(
            bot_id:       bot["id"],
            username:     bot["username"],
            display_name: bot["first_name"]
          )
        rescue Messaging::Error => e
          account.update!(status: :error, last_error: e.message.truncate(255))
          Messaging::Result.failure(code: "TELEGRAM_API_ERROR", message: e.message)
        end

        def send_message(message)
          client   = Client.new(credentials)
          chat_id  = message.to_phone_number

          resp = case message.message_type.to_sym
          when :text
            client.send_text(chat_id: chat_id, text: message.body.to_s)
          when :image
            medium = message.message_medium
            client.send_photo(
              chat_id: chat_id,
              photo:   medium&.url || medium&.provider_media_id,
              caption: medium&.caption
            )
          when :document
            medium = message.message_medium
            client.send_document(
              chat_id:   chat_id,
              document:  medium&.url || medium&.provider_media_id,
              caption:   medium&.caption,
              filename:  medium&.filename
            )
          when :audio
            medium = message.message_medium
            client.send_audio(
              chat_id: chat_id,
              audio:   medium&.url || medium&.provider_media_id,
              caption: medium&.caption
            )
          when :video
            medium = message.message_medium
            client.send_video(
              chat_id: chat_id,
              video:   medium&.url || medium&.provider_media_id,
              caption: medium&.caption
            )
          else
            client.send_text(chat_id: chat_id, text: message.body.to_s)
          end

          Messaging::Result.success(external_id: resp["message_id"].to_s)
        rescue Messaging::Error => e
          Messaging::Result.failure(code: "TELEGRAM_SEND_ERROR", message: e.message)
        end

        def normalize_status(raw_status)
          raw_status.to_s
        end

        # Download raw file bytes given a Telegram file_id.
        def download_media(file_id)
          client    = Client.new(credentials)
          file_info = client.get_file(file_id)
          file_path = file_info["file_path"]
          return nil unless file_path.present?

          client.download_file(file_path)
        rescue Messaging::Error
          nil
        end

        private

        def credentials_class
          Credentials
        end

        def setup_webhook(client)
          secret = credentials.webhook_secret || SecureRandom.hex(32)
          url    = "#{webhook_host}/api/webhooks/telegram/bot"

          client.set_webhook(url: url, secret_token: secret)

          # Persist the generated secret so the webhook controller can verify it.
          if credentials.webhook_secret.blank?
            raw = JSON.parse(account.credentials.presence || "{}")
            raw["webhook_secret"] = secret
            account.update!(credentials: raw.to_json)
          end
        rescue Messaging::Error => e
          Rails.logger.warn("[Telegram] Webhook setup failed: #{e.message}")
        end

        def webhook_host
          ENV.fetch("TELEGRAM_WEBHOOK_HOST", "")
        end
      end
    end
  end
end
