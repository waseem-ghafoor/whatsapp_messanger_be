module Messaging
  module PhoneNumber
    E164_RE = /\A\+[1-9]\d{6,14}\z/

    def self.normalize(raw)
      digits = raw.to_s.gsub(/[^0-9+]/, "")
      digits = "+#{digits}" unless digits.start_with?("+")
      digits
    end

    def self.valid?(raw)
      normalize(raw).match?(E164_RE)
    end

    def self.normalize!(raw)
      result = normalize(raw)
      raise Messaging::PermanentError, "Invalid phone number: #{raw.inspect}" unless valid?(result)

      result
    end
  end
end
