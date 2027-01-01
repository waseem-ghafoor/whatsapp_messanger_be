require "net/http"

module Messaging
  # Downloads inbound media and attaches it to Active Storage.
  # Enforces a size allowlist (16 MB) and mime-type allowlist.
  #
  # Two sources:
  #   - provider_media_id (WhatsApp, Telegram): resolved through the adapter,
  #     which fetches a short-lived URL and downloads it with credentials.
  #   - url (Messenger, Instagram): a public Meta CDN link that expires within
  #     days, so it is copied into storage while it still works.
  class DownloadInboundMediaJob < ApplicationJob
    queue_as :messaging

    retry_on Messaging::TransientError, wait: :polynomially_longer, attempts: 5

    # Only Meta's CDNs are fetched directly, so a crafted webhook can't make
    # the server request an arbitrary (e.g. internal) address.
    DIRECT_URL_HOSTS = /\A([a-z0-9-]+\.)*(fbcdn\.net|fbsbx\.com|cdninstagram\.com)\z/i
    CONNECT_TIMEOUT  = 5
    READ_TIMEOUT     = 30

    def perform(message_medium_id)
      medium = MessageMedium.find_by(id: message_medium_id)
      return unless medium
      return if medium.file.attached?

      if medium.provider_media_id.present?
        download_by_media_id(medium)
      elsif medium.url.present?
        download_by_url(medium)
      end
    end

    private

    def download_by_media_id(medium)
      adapter = medium.message.messaging_account.adapter

      metadata_resp = adapter.fetch_media(medium.provider_media_id)
      return unless metadata_resp[:url]

      content_type = metadata_resp[:mime_type].to_s.split(";").first.to_s.strip.presence
      remote_size  = metadata_resp[:file_size].to_i
      return unless acceptable?(medium, content_type, remote_size)

      attach(medium, adapter.download_media(metadata_resp[:url]), content_type)
    end

    def download_by_url(medium)
      uri = URI.parse(medium.url)
      unless uri.is_a?(URI::HTTPS) && uri.host.to_s.match?(DIRECT_URL_HOSTS)
        Rails.logger.warn("DownloadInboundMediaJob: refused URL host=#{uri.host} for medium #{medium.id}")
        return
      end

      http = Net::HTTP.new(uri.host, uri.port)
      http.use_ssl      = true
      http.open_timeout = CONNECT_TIMEOUT
      http.read_timeout = READ_TIMEOUT
      resp = http.request(Net::HTTP::Get.new(uri))
      raise Messaging::TransientError, "Media download failed: HTTP #{resp.code}" if resp.code.to_i >= 500
      unless resp.is_a?(Net::HTTPSuccess)
        Rails.logger.warn("DownloadInboundMediaJob: HTTP #{resp.code} for medium #{medium.id}")
        return
      end

      bytes = resp.body.to_s
      # Sniff the bytes rather than trusting the response header.
      content_type = Marcel::MimeType.for(StringIO.new(bytes), declared_type: resp["Content-Type"].to_s.split(";").first)
      return unless acceptable?(medium, content_type, bytes.bytesize)

      attach(medium, bytes, content_type)
    rescue URI::InvalidURIError
      Rails.logger.warn("DownloadInboundMediaJob: invalid URL for medium #{medium.id}")
    rescue Net::OpenTimeout, Net::ReadTimeout, SocketError, Errno::ECONNREFUSED, Errno::ECONNRESET, OpenSSL::SSL::SSLError => e
      raise Messaging::TransientError, "Media download failed: #{e.class}"
    end

    def acceptable?(medium, content_type, size)
      unless MessageMedium::ALLOWED_MIME_TYPES.include?(content_type)
        Rails.logger.warn("DownloadInboundMediaJob: rejected mime_type=#{content_type} for medium #{medium.id}")
        return false
      end
      if size > MessageMedium::MAX_FILE_SIZE
        Rails.logger.warn("DownloadInboundMediaJob: file too large (#{size} bytes) for medium #{medium.id}")
        return false
      end
      true
    end

    def attach(medium, raw_bytes, content_type)
      return if raw_bytes.nil?

      if raw_bytes.bytesize > MessageMedium::MAX_FILE_SIZE
        Rails.logger.warn("DownloadInboundMediaJob: downloaded file too large for medium #{medium.id}")
        return
      end

      medium.file.attach(
        io:           StringIO.new(raw_bytes),
        filename:     medium.filename.presence || "media_#{medium.id}",
        content_type: content_type
      )
      medium.update!(mime_type: content_type, file_size: raw_bytes.bytesize)
      Realtime.message_changed(medium.message)
    end
  end
end
