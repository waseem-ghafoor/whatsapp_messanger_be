module Webhooks
  # Guards against SSRF by resolving the hostname and rejecting private ranges.
  # Also enforces https:// (except http://localhost in development).
  #
  # DNS-rebinding protection (WA-008):
  # Validation at save time is not sufficient — an attacker can register a
  # hostname that resolves to a public IP during the check but switches to an
  # internal IP when the actual request is made.  To defend against this we
  # expose #safe_addresses which callers (e.g. DeliverJob) MUST pass to
  # Net::HTTP via a custom resolver so the HTTP client connects to the
  # already-validated IP rather than performing a fresh DNS lookup.
  class UrlValidator
    PRIVATE_RANGES = [
      IPAddr.new("10.0.0.0/8"),
      IPAddr.new("172.16.0.0/12"),
      IPAddr.new("192.168.0.0/16"),
      IPAddr.new("127.0.0.0/8"),
      IPAddr.new("169.254.0.0/16"),  # link-local / metadata
      IPAddr.new("::1/128"),
      IPAddr.new("fc00::/7"),
      IPAddr.new("fe80::/10")
    ].freeze

    attr_reader :safe_addresses

    def self.safe?(url)
      new(url).safe?
    end

    def initialize(url)
      @url = url.to_s
      @safe_addresses = []
    end

    def safe?
      uri = URI.parse(@url)
      return false unless allowed_scheme?(uri)
      return true if Rails.env.development? && uri.host == "localhost"

      addresses = Resolv.getaddresses(uri.host)
      return false if addresses.empty?

      safe = addresses.select { |addr| !private_address?(addr) }
      return false if safe.empty?

      # Store the validated IPs so the caller can pin the connection to them,
      # preventing DNS rebinding between validation and the actual HTTP request.
      @safe_addresses = safe
      true
    rescue URI::InvalidURIError, Resolv::ResolvError, SocketError
      false
    end

    private

    def allowed_scheme?(uri)
      return true if uri.scheme == "https"
      Rails.env.development? && uri.scheme == "http" && uri.host == "localhost"
    end

    def private_address?(addr_str)
      ip = IPAddr.new(addr_str)
      PRIVATE_RANGES.any? { |range| range.include?(ip) }
    rescue IPAddr::InvalidAddressError
      true
    end
  end
end
