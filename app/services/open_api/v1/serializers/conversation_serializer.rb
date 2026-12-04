module OpenApi
  module V1
    module Serializers
      class ConversationSerializer
        def self.call(conversation)
          {
            id:                   conversation.id,
            messaging_account_id: conversation.messaging_account_id,
            contact_phone_number: conversation.contact_phone_number,
            contact_name:         conversation.contact_name,
            status:               conversation.status,
            unread_count:         conversation.unread_count,
            last_message_at:      conversation.last_message_at&.iso8601,
            last_inbound_at:      conversation.last_inbound_at&.iso8601,
            created_at:           conversation.created_at.iso8601,
            updated_at:           conversation.updated_at.iso8601
          }
        end
      end
    end
  end
end
