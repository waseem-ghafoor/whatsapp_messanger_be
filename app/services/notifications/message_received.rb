module Notifications
  # Adds an inbound message to the bell of every member of the organization
  # and pushes it to the ones who are online.
  class MessageReceived
    def self.call(message)
      organization_id = message.messaging_account.organization_id
      user_ids = Membership.where(organization_id: organization_id).pluck(:user_id)
      return if user_ids.empty?

      rows = user_ids.map do |user_id|
        { organization_id: organization_id, user_id: user_id, message_id: message.id,
          conversation_id: message.conversation_id, kind: "message_received" }
      end
      inserted = Notification.insert_all(rows, unique_by: %i[user_id message_id], returning: :id)

      notifications = Notification.where(id: inserted.rows.flatten)
                                  .includes(:message, conversation: :messaging_account).to_a
      unread = Notification.unread.where(organization_id: organization_id, user_id: user_ids).group(:user_id).count

      notifications.each do |n|
        Realtime.to_user(n.user_id, organization_id, type: "notification.created",
                         notification: Serializer.call(n), unread_count: unread[n.user_id].to_i)
      end
    rescue StandardError => e
      # The message itself is already saved; never fail (and retry) the webhook over its bell entry.
      Rails.logger.error("[notifications] message_id=#{message.id} error=#{e.class}: #{e.message}")
    end
  end
end
