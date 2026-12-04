module Webhooks
  # Builds the canonical webhook payload body for a messaging event.
  class PayloadBuilder
    def self.call(event_type, message)
      new(event_type, message).call
    end

    def initialize(event_type, message)
      @event_type = event_type
      @message    = message
    end

    def call
      {
        event:    @event_type,
        created_at: Time.current.iso8601,
        data: {
          message: message_payload
        }
      }.to_json
    end

    private

    def message_payload
      msg = @message
      {
        id:                  msg.id,
        external_id:         msg.external_id,
        conversation_id:     msg.conversation_id,
        messaging_account_id: msg.messaging_account_id,
        direction:           msg.direction,
        message_type:        msg.message_type,
        status:              msg.status,
        from_phone_number:   msg.from_phone_number,
        to_phone_number:     msg.to_phone_number,
        body:                msg.body,
        sent_at:             msg.sent_at&.iso8601,
        delivered_at:        msg.delivered_at&.iso8601,
        read_at:             msg.read_at&.iso8601,
        failed_at:           msg.failed_at&.iso8601,
        created_at:          msg.created_at.iso8601
      }
    end
  end
end
