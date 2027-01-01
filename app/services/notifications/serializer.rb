module Notifications
  class Serializer
    PREVIEW_LENGTH = 200

    def self.call(notification)
      conversation = notification.conversation
      message      = notification.message
      account      = conversation.messaging_account

      {
        id:                 notification.id,
        kind:               notification.kind,
        read_at:            notification.read_at,
        created_at:         notification.created_at,
        conversation_id:    notification.conversation_id,
        message_id:         notification.message_id,
        message_type:       message.message_type,
        preview:            message.body.to_s.truncate(PREVIEW_LENGTH),
        contact_name:       conversation.contact_name.presence || conversation.contact_phone_number,
        contact_phone:      conversation.contact_phone_number,
        contact_avatar_url: conversation.contact_avatar_url,
        channel:            account.channel,
        account_name:       account.display_name.presence || account.name
      }
    end
  end
end
