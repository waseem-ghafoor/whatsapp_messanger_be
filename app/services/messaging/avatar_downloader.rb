require "net/http"

module Messaging
  # Downloads a profile picture from Meta's CDN so it can be kept in Active
  # Storage instead of hot-linking Meta's signed, expiring (and, for Messenger,
  # slow redirecting) URLs. Returns an attachable hash, or nil when the picture
  # is missing or unsafe. Raises Messaging::TransientError on network or 5xx
  # failures so jobs can retry.
  class AvatarDownloader
    # Only Meta's CDNs are fetched, so a URL can't point the server elsewhere.
    ALLOWED_HOSTS   = /\A([a-z0-9-]+\.)*(fbcdn\.net|fbsbx\.com|cdninstagram\.com|whatsapp\.net)\z/i
    EXTENSIONS      = { "image/jpeg" => "jpg", "image/png" => "png", "image/webp" => "webp", "image/gif" => "gif" }.freeze
    MAX_SIZE        = 5.megabytes
    MAX_REDIRECTS   = 3
    CONNECT_TIMEOUT = 5
    READ_TIMEOUT    = 15

    def self.call(url, basename:)
      new.call(url, basename: basename)
    end

    def call(url, basename:)
      return if url.blank?

      bytes, content_type = download(url)
      return unless bytes

      { io: StringIO.new(bytes), filename: "#{basename}.#{EXTENSIONS.fetch(content_type)}", content_type: content_type }
    end

    private

    def download(url, redirects = 0)
      uri = URI.parse(url)
      unless uri.is_a?(URI::HTTPS) && uri.host.to_s.match?(ALLOWED_HOSTS)
        Rails.logger.warn("AvatarDownloader: refused avatar URL host=#{uri.host}")
        return
      end

      http = Net::HTTP.new(uri.host, uri.port)
      http.use_ssl      = true
      http.open_timeout = CONNECT_TIMEOUT
      http.read_timeout = READ_TIMEOUT
      resp = http.request(Net::HTTP::Get.new(uri))

      if resp.is_a?(Net::HTTPRedirection) && redirects < MAX_REDIRECTS
        return download(URI.join(url, resp["Location"].to_s).to_s, redirects + 1)
      end
      raise Messaging::TransientError, "Avatar download failed: HTTP #{resp.code}" if resp.code.to_i >= 500
      unless resp.is_a?(Net::HTTPSuccess)
        Rails.logger.warn("AvatarDownloader: HTTP #{resp.code} fetching avatar")
        return
      end

      bytes = resp.body.to_s
      content_type = Marcel::MimeType.for(StringIO.new(bytes))
      unless EXTENSIONS.key?(content_type) && bytes.bytesize <= MAX_SIZE
        Rails.logger.warn("AvatarDownloader: rejected avatar type=#{content_type} size=#{bytes.bytesize}")
        return
      end

      [ bytes, content_type ]
    rescue URI::InvalidURIError
      Rails.logger.warn("AvatarDownloader: invalid avatar URL")
      nil
    rescue Net::OpenTimeout, Net::ReadTimeout, SocketError, Errno::ECONNREFUSED, Errno::ECONNRESET, OpenSSL::SSL::SSLError => e
      raise Messaging::TransientError, "Avatar download failed: #{e.class}"
    end
  end
end
