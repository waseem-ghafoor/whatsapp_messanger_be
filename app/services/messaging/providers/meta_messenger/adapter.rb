module Messaging
  module Providers
    module MetaMessenger
      class Adapter < Messaging::Providers::BaseAdapter
        CHANNEL = "facebook_messenger"

        def connection_check
          client = Client.new(credentials)
          page_data = client.page_info

          account.update!(
            status:                :connected,
            connection_checked_at: Time.current,
            display_name:          page_data["name"],
            external_number_id:    page_data["id"]
          )

          Messaging::SyncAccountAvatarJob.perform_later(account.id)

          Messaging::Result.success(page_id: page_data["id"], name: page_data["name"])
        rescue Messaging::Error => e
          account.update!(status: :error, last_error: e.message.truncate(255))
          Messaging::Result.failure(code: "META_API_ERROR", message: e.message)
        end

        def profile_picture_url
          Client.new(credentials).page_picture_url
        end

        def send_message(message)
          client = Client.new(credentials)

          resp = case message.message_type.to_sym
          when :text
            client.send_text(to: message.to_phone_number, body: message.body)
          when :image, :video, :audio, :document
            medium = message.message_medium
            if medium&.url.blank? && medium&.file&.attached?
              blob = medium.file.blob
              blob.open do |file|
                client.send_media_file(
                  to:           message.to_phone_number,
                  type:         message.message_type,
                  io:           file,
                  filename:     medium.filename.presence || blob.filename.to_s,
                  content_type: blob.content_type
                )
              end
            else
              client.send_media(
                to:      message.to_phone_number,
                type:    message.message_type,
                url:     medium&.url,
                caption: medium&.caption
              )
            end
          else
            client.send_text(to: message.to_phone_number, body: message.body.to_s)
          end

          mid = resp["message_id"]
          Messaging::Result.success(external_id: mid)
        end

        def fetch_contact_profile(psid)
          data = Client.new(credentials).user_profile(psid)
          name = data["name"].presence || [ data["first_name"], data["last_name"] ].compact_blank.join(" ")
          { name: name.presence, avatar_url: data["profile_pic"].presence }
        end

        def normalize_status(raw_status)
          raw_status.to_s
        end

        def parse_webhook(headers:, raw_body:, params:)
          payload = JSON.parse(raw_body)
          parsed  = WebhookParser.call(payload)
          Messaging::Result.success(parsed: parsed)
        rescue JSON::ParserError => e
          Messaging::Result.failure(code: "PARSE_ERROR", message: e.message)
        end

        def verify_webhook_signature(headers:, raw_body:)
          signature = headers["X-Hub-Signature-256"].to_s
          return Messaging::Result.failure(code: "MISSING_SIGNATURE", message: "No signature") if signature.blank?

          secret   = ENV.fetch("META_APP_SECRET", "")
          expected = "sha256=" + OpenSSL::HMAC.hexdigest("SHA256", secret, raw_body)

          if ActiveSupport::SecurityUtils.secure_compare(expected, signature)
            Messaging::Result.success
          else
            Messaging::Result.failure(code: "INVALID_SIGNATURE", message: "Signature mismatch")
          end
        end

        private

        def credentials_class
          Credentials
        end
      end
    end
  end
end
