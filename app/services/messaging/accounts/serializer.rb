module Messaging
  module Accounts
    class Serializer
      FIELDS = %w[
        id name channel provider phone_number display_name
        status webhook_status token_expires_at connection_checked_at created_at
      ].freeze

      def self.call(account)
        account.as_json(only: FIELDS)
      end

      def self.collection(accounts)
        accounts.map { |a| call(a) }
      end
    end
  end
end
