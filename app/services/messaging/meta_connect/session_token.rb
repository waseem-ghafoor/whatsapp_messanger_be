module Messaging
  module MetaConnect
    # Wraps the customer's long-lived Facebook user token in an encrypted,
    # expiring blob bound to the user and organization that started the flow.
    # The browser carries the blob between "list pages" and "connect pages"
    # but cannot read the token inside it, and nothing is stored server-side.
    class SessionToken
      PURPOSE = "meta_connect_session".freeze
      TTL     = 15.minutes

      def self.encode(user:, organization:, user_token:)
        encryptor.encrypt_and_sign(
          { "u" => user.id.to_s, "o" => organization.id.to_s, "t" => user_token },
          expires_in: TTL, purpose: PURPOSE
        )
      end

      # Returns the user token, or nil when the blob is invalid, expired, or
      # was issued to a different user / organization.
      def self.decode(blob, user:, organization:)
        data = encryptor.decrypt_and_verify(blob.to_s, purpose: PURPOSE)
        return nil unless data.is_a?(Hash)
        return nil unless data["u"] == user.id.to_s && data["o"] == organization.id.to_s

        data["t"]
      rescue ActiveSupport::MessageEncryptor::InvalidMessage, ActiveSupport::MessageVerifier::InvalidSignature
        nil
      end

      def self.encryptor
        key = Rails.application.key_generator.generate_key(PURPOSE, ActiveSupport::MessageEncryptor.key_len)
        ActiveSupport::MessageEncryptor.new(key)
      end
      private_class_method :encryptor
    end
  end
end
