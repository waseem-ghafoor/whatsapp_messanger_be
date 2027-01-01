class ReopenSnoozedConversationsJob < ApplicationJob
  queue_as :default

  def perform
    Conversation.reopen_due_snoozed!
  end
end
