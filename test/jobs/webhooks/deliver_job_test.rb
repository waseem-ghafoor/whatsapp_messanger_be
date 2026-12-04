require "test_helper"

module Webhooks
  class DeliverJobTest < ActiveSupport::TestCase
    setup do
      @webhook  = api_webhooks(:owner_webhook)
      @event    = webhook_events(:owner_event)
      @delivery = ApiWebhookDelivery.create!(
        webhook_event: @event,
        api_webhook:   @webhook,
        status: :pending
      )
      Resolv.stubs(:getaddresses).returns([ "93.184.216.34" ])
    end

    test "2xx response marks delivery as delivered" do
      stub_delivery(status: 200, body: "OK")
      Webhooks::DeliverJob.new.perform(@delivery.id)

      assert_equal "delivered", @delivery.reload.status
      assert_not_nil @delivery.delivered_at
      assert_equal 200, @delivery.response_status
    end

    test "4xx permanent failure marks delivery as failed without retry" do
      stub_delivery(status: 404, body: "Not Found")
      assert_no_enqueued_jobs(only: Webhooks::DeliverJob) do
        Webhooks::DeliverJob.new.perform(@delivery.id)
      end

      assert_equal "failed", @delivery.reload.status
    end

    test "5xx response schedules retry" do
      stub_delivery(status: 500, body: "Error")
      Webhooks::DeliverJob.new.perform(@delivery.id)

      assert_equal "pending", @delivery.reload.status
      assert_not_nil @delivery.next_retry_at
    end

    test "response body is truncated to 1 kB" do
      big_body = "x" * 5000
      stub_delivery(status: 200, body: big_body)
      Webhooks::DeliverJob.new.perform(@delivery.id)

      assert_equal ApiWebhookDelivery::MAX_RESPONSE_BODY_LENGTH, @delivery.reload.response_body.length
    end

    test "exhausted after max attempts" do
      max = ENV.fetch("WEBHOOK_MAX_ATTEMPTS", "5").to_i
      @delivery.update_column(:attempts, max - 1)
      stub_delivery(status: 500, body: "Error")
      Webhooks::DeliverJob.new.perform(@delivery.id)

      assert_equal "exhausted", @delivery.reload.status
    end

    test "408 retries" do
      stub_delivery(status: 408, body: "Timeout")
      Webhooks::DeliverJob.new.perform(@delivery.id)
      assert_equal "pending", @delivery.reload.status
    end

    test "429 retries" do
      stub_delivery(status: 429, body: "Rate limited")
      Webhooks::DeliverJob.new.perform(@delivery.id)
      assert_equal "pending", @delivery.reload.status
    end

    private

    # WA-008: DeliverJob now connects directly to the validated IP to prevent
    # DNS rebinding. Stub both the IP-based URL (actual connection) and the
    # hostname URL so tests are resilient to future refactors.
    def stub_delivery(status:, body:)
      uri      = URI.parse(@webhook.url)
      ip_url   = "#{uri.scheme}://93.184.216.34#{uri.request_uri}"
      stub_request(:post, ip_url).to_return(status: status, body: body)
      stub_request(:post, @webhook.url).to_return(status: status, body: body)
    end
  end
end
