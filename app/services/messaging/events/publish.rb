module Messaging
  module Events
    # Single call site for all internal messaging events.
    # WA-004: logs a structured line. WA-005 plugs webhook fan-out in here.
    module Publish
      def self.call(name, message)
        Rails.logger.info(
          "[messaging.event] event=#{name} message_id=#{message.id} " \
          "account_id=#{message.messaging_account_id} direction=#{message.direction}"
        )

        # WA-005: Dispatcher registered via initializer; WA-004 code is never touched.
        @subscribers&.each do |subscriber|
          subscriber.call(name, message)
        rescue StandardError => e
          Rails.logger.error("[messaging.event] subscriber error event=#{name} error=#{e.message}")
        end
      end

      def self.subscribe(&block)
        @subscribers ||= []
        @subscribers << block
      end

      def self.reset_subscribers!
        @subscribers = []
      end
    end
  end
end
