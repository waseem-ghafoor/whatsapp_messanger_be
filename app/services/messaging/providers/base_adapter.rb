module Messaging
  module Providers
    class BaseAdapter
      attr_accessor :account

      # Verify that the account credentials are valid and the connection is live.
      # Returns a Messaging::Result.
      def connection_check
        raise NotImplementedError, "#{self.class}#connection_check is not implemented"
      end

      # Send a message record via this provider.
      # Returns a Messaging::Result with provider message id on success.
      def send_message(message)
        raise NotImplementedError, "#{self.class}#send_message is not implemented"
      end

      # Parse and normalise an inbound webhook payload.
      # Returns a Messaging::Result with a parsed event hash.
      def parse_webhook(headers:, raw_body:, params:)
        raise NotImplementedError, "#{self.class}#parse_webhook is not implemented"
      end

      # Verify the webhook signature on an inbound request.
      # Returns a Messaging::Result.
      def verify_webhook_signature(headers:, raw_body:)
        raise NotImplementedError, "#{self.class}#verify_webhook_signature is not implemented"
      end

      # Map a provider-specific status string to one of the internal status symbols:
      # :pending, :sent, :delivered, :read, :failed.
      def normalize_status(payload)
        raise NotImplementedError, "#{self.class}#normalize_status is not implemented"
      end

      # Look up a contact's display profile ({ name:, avatar_url: }) by the
      # channel's contact id. Returns nil for providers that offer no lookup.
      def fetch_contact_profile(_contact_id)
        nil
      end

      # URL of the connected account's own profile picture (Page picture,
      # Instagram profile photo, WhatsApp business profile photo), or nil.
      # Read by Messaging::Accounts::SyncAvatarJob after a connection check.
      def profile_picture_url
        nil
      end

      # Validate that +attrs+ contains all required credential fields.
      # Raises Messaging::PermanentError if any are missing.
      def validate_credentials(attrs)
        creds = credentials_class.new(attrs)
        return if creds.valid?

        missing = credentials_class::REQUIRED_KEYS.reject { |k| attrs[k].present? }
        raise Messaging::PermanentError, "Missing credential fields: #{missing.join(', ')}"
      end

      private

      def credentials
        credentials_class.from_json(account.credentials)
      end

      # Subclasses must return the provider-specific Credentials class.
      def credentials_class
        raise NotImplementedError, "#{self.class}#credentials_class is not implemented"
      end
    end
  end
end
