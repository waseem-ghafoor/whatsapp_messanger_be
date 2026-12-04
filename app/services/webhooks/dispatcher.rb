module Webhooks
  # Called from Messaging::Events::Publish to fan events out to customer webhooks.
  # Finds all active ApiWebhooks subscribed to the event, creates one WebhookEvent
  # and one ApiWebhookDelivery per endpoint, then enqueues delivery jobs.
  class Dispatcher
    def self.call(event_name, message)
      new(event_name, message).call
    end

    def initialize(event_name, message)
      @event_name = event_name
      @message    = message
    end

    def call
      organization = @message.messaging_account.organization
      applications = ApiApplication.active.for_owner(organization)
      return if applications.none?

      json_payload = Webhooks::PayloadBuilder.call(@event_name, @message)

      applications.each do |app|
        active_hooks = app.api_webhooks.active.select { |wh| wh.subscribed_to?(@event_name) }
        next if active_hooks.empty?

        webhook_event = WebhookEvent.create!(
          api_application: app,
          event_type:      @event_name,
          resource_type:   "message",
          resource_id:     @message.id,
          payload:         JSON.parse(json_payload)
        )

        active_hooks.each do |hook|
          delivery = ApiWebhookDelivery.create!(
            webhook_event: webhook_event,
            api_webhook:   hook,
            status:        :pending
          )
          Webhooks::DeliverJob.perform_later(delivery.id)
        end
      end
    end
  end
end
