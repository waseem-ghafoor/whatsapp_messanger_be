module Messaging
  class SendMessageJob < ApplicationJob
    queue_as :messaging

    retry_on Messaging::TransientError, Messaging::RateLimitedError,
             wait: :polynomially_longer, attempts: 5

    # UnknownProviderError: misconfiguration that a retry won't fix; mark the
    # message failed so it is visible and resendable instead of stuck pending.
    discard_on Messaging::PermanentError, Messaging::InvalidRecipientError,
               Messaging::UnknownProviderError do |job, error|
      message = Message.find_by(id: job.arguments.first)
      message&.apply_status!(:failed, occurred_at: Time.current,
                              error: { code: error.class.name, message: error.message.truncate(255) })
    end

    def perform(message_id)
      message = Message.find(message_id)
      return unless message.pending?

      account = message.messaging_account
      adapter = account.adapter

      result = adapter.send_message(message)

      if result.success?
        message.update!(external_id: result.data[:external_id])
        message.apply_status!(:sent, occurred_at: Time.current)
      else
        raise Messaging::PermanentError, result.message
      end
    rescue Messaging::AuthenticationError => e
      account = Message.find_by(id: message_id)&.messaging_account
      account&.update!(status: :error, last_error: e.message.truncate(255))
      raise
    end
  end
end
