module Messaging
  module Providers
    module MetaInstagram
      class Adapter < Messaging::Providers::BaseAdapter
        CHANNEL = "instagram"

        def connection_check
          client = Client.new(credentials)
          ig_data = client.instagram_account_info

          account.update!(
            status:                :connected,
            connection_checked_at: Time.current,
            display_name:          ig_data["name"] || ig_data["username"],
            external_number_id:    ig_data["id"]
          )

          Messaging::SyncAccountAvatarJob.perform_later(account.id)

          Messaging::Result.success(
            instagram_account_id: ig_data["id"],
            name:                 ig_data["name"],
            username:             ig_data["username"]
          )
        rescue Messaging::Error => e
          account.update!(status: :error, last_error: e.message.truncate(255))
          Messaging::Result.failure(code: "META_API_ERROR", message: e.message)
        end

        def profile_picture_url
          Client.new(credentials).profile_picture_url
        end

        def send_message(message)
          client = Client.new(credentials)

          resp = case message.message_type.to_sym
          when :text
            client.send_text(to: message.to_phone_number, body: message.body)
          when :image, :video, :audio, :document
            medium = message.message_medium
            if medium&.url.blank? && medium&.file&.attached?
              # Upload the bytes to Meta: a blob URL on a private/local
              # BACKEND_URL fails with "(#100) Upload attachment failure".
              blob = medium.file.blob
              attachment_id = blob.open do |file|
                client.upload_attachment(
                  type:         message.message_type,
                  io:           file,
                  filename:     medium.filename.presence || blob.filename.to_s,
                  content_type: blob.content_type
                )
              end
              client.send_attachment_id(to: message.to_phone_number, type: message.message_type, attachment_id: attachment_id)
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

        def fetch_contact_profile(igsid)
          data = Client.new(credentials).user_profile(igsid)
          name = data["name"].presence || data["username"].presence
          { name: name, avatar_url: data["profile_pic"].presence }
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
