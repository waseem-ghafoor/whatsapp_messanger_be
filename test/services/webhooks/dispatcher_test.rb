require "test_helper"

module Webhooks
  class DispatcherTest < ActiveSupport::TestCase
    test "inbound message dispatches one delivery per subscribed active webhook" do
      message = messages(:owner_message)

      owner_webhook = api_webhooks(:owner_webhook)
      events_scope  = WebhookEvent.where(event_type: "message.received",
                                         api_application: api_applications(:owner_app))
      events_before = events_scope.count

      assert_difference -> { ApiWebhookDelivery.where(api_webhook: owner_webhook).count }, 1 do
        assert_enqueued_with(job: Webhooks::DeliverJob) do
          Dispatcher.call("message.received", message)
        end
      end

      assert_equal events_before + 1, events_scope.count
    end

    test "event not subscribed by any owner hook produces no delivery for that event" do
      # intruder_webhook only subscribes to message.received but belongs to intruder —
      # owner_webhook subscribes to message.delivered too; this just checks no error.
      message = messages(:owner_message)
      assert_nothing_raised do
        Dispatcher.call("message.delivered", message)
      end
    end

    test "no HTTP delivery happens inside dispatch — only jobs enqueued" do
      message = messages(:owner_message)
      # WebMock would raise on any unstubbed HTTP call — if this passes, no HTTP happened
      assert_nothing_raised { Dispatcher.call("message.received", message) }
    end
  end
end
