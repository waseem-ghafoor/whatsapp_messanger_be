module Messaging
  # Re-queues a failed outbound message on its original conversation.
  # The message row is reused (not duplicated) so the thread shows one bubble.
  class RetryMessage
    def self.call(message)
      new(message).call
    end

    def initialize(message)
      @message = message
    end

    def call
      unless @message.outbound? && @message.failed?
        return Messaging::Result.failure(code: "NOT_RETRYABLE", message: "Only failed outbound messages can be resent")
      end

      unless @message.messaging_account.sendable?
        return Messaging::Result.failure(code: "WHATSAPP_NOT_CONNECTED",
                                         message: "Account is not connected or has no credentials")
      end

      last_inbound = @message.conversation.last_inbound_at
      if !@message.template? && (last_inbound.nil? || last_inbound < 24.hours.ago)
        return Messaging::Result.failure(
          code: "OUTSIDE_SERVICE_WINDOW",
          message: "No inbound message from this contact in the last 24 hours; the message can no longer be resent"
        )
      end

      # Clearing external_id keeps a late status webhook for the failed attempt
      # from matching (and re-failing) the new attempt.
      @message.update!(status: :pending, error_code: nil, error_message: nil,
                       failed_at: nil, external_id: nil)
      Messaging::SendMessageJob.perform_later(@message.id)

      Messaging::Result.success(@message)
    end
  end
end
