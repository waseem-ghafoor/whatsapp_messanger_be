module Messaging
  # Permanently deletes a connected account with its conversations, messages,
  # templates and broadcasts. Contacts belong to the organization and are kept.
  class RemoveAccount
    def self.call(account) = new(account).call

    def initialize(account)
      @account = account
    end

    # Rows are deleted in bulk, not through each model's callbacks, so an
    # account with a long history can be removed within one request.
    def call
      # The lock makes inbound messages for this account wait until we are done.
      @account.with_lock do
        conversations = Conversation.where(messaging_account_id: @account.id)
        messages      = Message.where(messaging_account_id: @account.id)
        broadcasts    = Broadcast.where(messaging_account_id: @account.id)

        # Destroyed one by one so that their stored files are purged too.
        MessageMedium.where(message_id: messages.select(:id)).joins(:file_attachment).find_each(&:destroy!)

        BroadcastRecipient.where(broadcast_id: broadcasts.select(:id)).delete_all
        BroadcastRecipient.where(message_id: messages.select(:id)).update_all(message_id: nil)
        broadcasts.delete_all

        Labeling.where(labelable_type: "Conversation", labelable_id: conversations.select(:id)).delete_all
        [ ConversationStatusEvent, InternalNote, ScheduledMessage ].each do |model|
          model.where(conversation_id: conversations.select(:id)).delete_all
        end

        # Raw webhook payloads contain message text.
        ProviderWebhookEvent.where(messaging_account_id: @account.id).delete_all

        messages.delete_all
        conversations.delete_all
        MessageTemplate.where(messaging_account_id: @account.id).delete_all

        @account.destroy!
      end
    end
  end
end
