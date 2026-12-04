module Messaging
  module Messages
    class Serializer
      FIELDS = %w[
        id conversation_id messaging_account_id provider external_id
        direction message_type status from_phone_number to_phone_number
        body error_code error_message sent_at delivered_at read_at failed_at created_at
      ].freeze

      def self.call(message)
        message.as_json(only: FIELDS)
      end

      def self.collection(messages)
        messages.map { |m| call(m) }
      end
    end
  end
end
