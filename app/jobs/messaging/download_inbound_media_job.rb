module Messaging
  # Downloads a short-lived Meta media URL and attaches it to Active Storage.
  # Enforces a size allowlist (16 MB) and mime-type allowlist.
  class DownloadInboundMediaJob < ApplicationJob
    queue_as :messaging

    retry_on Messaging::TransientError, wait: :polynomially_longer, attempts: 5

    def perform(message_medium_id)
      medium = MessageMedium.find_by(id: message_medium_id)
      return unless medium
      return if medium.file.attached?
      return if medium.provider_media_id.blank?

      account = medium.message.messaging_account
      adapter = account.adapter

      metadata_resp = adapter.fetch_media(medium.provider_media_id)
      return unless metadata_resp[:url]

      download_url  = metadata_resp[:url]
      content_type  = metadata_resp[:mime_type].to_s.split(";").first.strip.presence
      remote_size   = metadata_resp[:file_size].to_i

      unless MessageMedium::ALLOWED_MIME_TYPES.include?(content_type)
        Rails.logger.warn("DownloadInboundMediaJob: rejected mime_type=#{content_type} for medium #{message_medium_id}")
        return
      end

      if remote_size > 0 && remote_size > MessageMedium::MAX_FILE_SIZE
        Rails.logger.warn("DownloadInboundMediaJob: file too large (#{remote_size} bytes) for medium #{message_medium_id}")
        return
      end

      raw_bytes = adapter.download_media(download_url)
      return if raw_bytes.nil?

      if raw_bytes.bytesize > MessageMedium::MAX_FILE_SIZE
        Rails.logger.warn("DownloadInboundMediaJob: downloaded file too large for medium #{message_medium_id}")
        return
      end

      filename = medium.filename.presence || "media_#{medium.id}"
      medium.file.attach(
        io:           StringIO.new(raw_bytes),
        filename:     filename,
        content_type: content_type
      )
      medium.update!(
        mime_type: content_type,
        file_size: raw_bytes.bytesize
      )
    end
  end
end
