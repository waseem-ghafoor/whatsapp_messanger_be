module Webhooks
  # Builds and verifies X-Webhook-Signature headers.
  # Format: t=<unix_timestamp>,v1=<hex_hmac_sha256_over_"t.body">
  class Signer
    TOLERANCE_SECONDS = 300

    def self.sign(secret:, body:, timestamp: Time.current.to_i)
      payload    = "#{timestamp}.#{body}"
      hmac       = OpenSSL::HMAC.hexdigest("SHA256", secret, payload)
      "t=#{timestamp},v1=#{hmac}"
    end

    def self.verify(secret:, body:, header:, tolerance: TOLERANCE_SECONDS)
      return false if header.blank?

      parts = header.split(",").each_with_object({}) do |part, h|
        k, v = part.split("=", 2)
        h[k] = v
      end

      timestamp = parts["t"].to_i
      v1        = parts["v1"]
      return false if timestamp.zero? || v1.blank?

      if tolerance
        age = (Time.current.to_i - timestamp).abs
        return false if age > tolerance
      end

      expected_payload = "#{timestamp}.#{body}"
      expected_hmac    = OpenSSL::HMAC.hexdigest("SHA256", secret, expected_payload)
      ActiveSupport::SecurityUtils.secure_compare(expected_hmac, v1)
    end
  end
end
