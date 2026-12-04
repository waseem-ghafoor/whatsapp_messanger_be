module OpenApi
  module V1
    module Serializers
      class MessageSerializer
        def self.call(message)
          data = {
            id:                   message.id,
            conversation_id:      message.conversation_id,
            messaging_account_id: message.messaging_account_id,
            external_id:          message.external_id,
            direction:            message.direction,
            message_type:         message.message_type,
            status:               message.status,
            from_phone_number:    message.from_phone_number,
            to_phone_number:      message.to_phone_number,
            body:                 message.body,
            sent_at:              message.sent_at&.iso8601,
            delivered_at:         message.delivered_at&.iso8601,
            read_at:              message.read_at&.iso8601,
            failed_at:            message.failed_at&.iso8601,
            error_code:           message.error_code,
            error_message:        message.error_message,
            created_at:           message.created_at.iso8601,
            updated_at:           message.updated_at.iso8601
          }

          if (medium = message.message_medium)
            data[:media] = {
              caption:  medium.caption,
              url:      medium.url,
              filename: medium.filename,
              mime_type: medium.mime_type,
              file_size: medium.file_size
            }.compact
            if medium.file.attached?
              data[:media][:signed_url] = Rails.application.routes.url_helpers
                .rails_blob_url(medium.file, only_path: false)
            end
          end

          data
        end
      end
    end
  end
end
