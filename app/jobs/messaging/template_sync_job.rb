module Messaging
  # Syncs templates from Meta for one (or all) WhatsApp messaging accounts.
  # Enqueued on account connect and nightly.
  class TemplateSyncJob < ApplicationJob
    queue_as :messaging

    # Pass a specific account id, or nil to sync all connected WhatsApp accounts.
    def perform(messaging_account_id = nil)
      accounts = if messaging_account_id
        MessagingAccount.where(id: messaging_account_id, provider: "meta_whatsapp", status: "connected")
      else
        MessagingAccount.where(provider: "meta_whatsapp", status: "connected")
      end

      accounts.find_each do |account|
        Templates::Sync.call(account)
      end
    end
  end
end
