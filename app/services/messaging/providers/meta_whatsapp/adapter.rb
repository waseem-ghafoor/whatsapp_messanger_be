module Messaging
  module Providers
    module MetaWhatsapp
      class Adapter < Messaging::Providers::BaseAdapter
        def connection_check
          client = Client.new(credentials)

          phone_data = client.phone_number
          waba_data  = client.business_account

          problem    = receiving_problem(phone_data)

          attrs = {
            status:                problem ? :error : :connected,
            last_error:            problem&.truncate(255),
            connection_checked_at: Time.current,
            display_name:          phone_data["verified_name"],
            phone_number:          phone_data["display_phone_number"]
          }
          # Replace the generic "WhatsApp Account" with the business name Meta
          # shows on the number (or the number itself), so accounts can be told
          # apart. A name the user chose is never overwritten.
          friendly = phone_data["verified_name"].presence || phone_data["display_phone_number"].presence
          attrs[:name] = friendly if friendly && account.placeholder_name?
          account.update!(attrs)
          return Messaging::Result.failure(code: "NUMBER_NOT_ACTIVE", message: problem) if problem

          Messaging::SyncAccountAvatarJob.perform_later(account.id)
          Messaging::TemplateSyncJob.perform_later(account.id)

          Messaging::Result.success(
            display_phone_number: phone_data["display_phone_number"],
            verified_name:        phone_data["verified_name"],
            quality_rating:       phone_data["quality_rating"]
          )
        rescue Messaging::Error => e
          account.update!(status: :error, last_error: e.message.truncate(255))
          Messaging::Result.failure(code: "META_API_ERROR", message: e.message)
        end

        # Meta answers for a number that was never moved to the Cloud API, but
        # delivers none of its messages to us.
        def receiving_problem(phone_data)
          platform = phone_data["platform_type"]
          return if platform.blank? || platform == "CLOUD_API"

          if phone_data["is_on_biz_app"]
            "This number is still only in the WhatsApp Business phone app, so its messages don't reach the inbox. " \
              "Connect it again and choose \"Keep using the phone app\"."
          else
            "This number isn't registered with WhatsApp's Cloud API yet, so its messages don't reach the inbox. Connect it again to register it."
          end
        end
        private :receiving_problem

        def profile_picture_url
          Client.new(credentials).business_profile_picture_url
        end

        def send_message(message)
          client = Client.new(credentials)

          resp = case message.message_type.to_sym
          when :text
                   client.send_text(to: message.to_phone_number, body: message.body)
          when :image, :video, :document, :audio
                   medium    = message.message_medium
                   media_url = medium&.url
                   media_id  = medium&.provider_media_id unless media_url
                   media_id  = upload_attachment(client, medium) if media_url.blank? && media_id.blank? && medium&.file&.attached?
                   client.send_media(
                     to:       message.to_phone_number,
                     type:     message.message_type,
                     url:      media_url,
                     media_id: media_id,
                     caption:  medium&.caption,
                     filename: medium&.filename
                   )
          when :template
                   tpl = message.payload.fetch("template", {})
                   client.send_template(
                     to:         message.to_phone_number,
                     name:       tpl["name"],
                     language:   tpl["language"],
                     components: tpl["components"] || []
                   )
          when :interactive
                   client.send_interactive(
                     to:          message.to_phone_number,
                     interactive: message.payload.fetch("interactive", {})
                   )
          else
                   client.send_text(to: message.to_phone_number, body: message.body.to_s)
          end

          wamid = resp.dig("messages", 0, "id")
          Messaging::Result.success(external_id: wamid)
        end

        def normalize_status(raw_status)
          raw_status.to_s
        end

        # Fetch media metadata from Meta (returns {url:, mime_type:, file_size:}).
        def fetch_media(media_id)
          data = Client.new(credentials).fetch_media_metadata(media_id)
          { url: data["url"], mime_type: data["mime_type"], file_size: data["file_size"].to_i }
        rescue Messaging::Error
          {}
        end

        # Download raw bytes from a Meta media URL.
        def download_media(url)
          Client.new(credentials).download_media_bytes(url)
        rescue Messaging::Error
          nil
        end

        private

        # A file uploaded from the inbox has no URL Meta can fetch, so push
        # the bytes to /media first and send by id. The id is stored so a
        # retry doesn't upload the file twice.
        def upload_attachment(client, medium)
          blob = medium.file.blob
          media_id = blob.open do |file|
            client.upload_media(
              io:           file,
              filename:     medium.filename.presence || blob.filename.to_s,
              content_type: blob.content_type
            )
          end.fetch("id")
          medium.update!(provider_media_id: media_id, mime_type: medium.mime_type.presence || blob.content_type)
          media_id
        end

        def credentials_class
          Credentials
        end
      end
    end
  end
end
