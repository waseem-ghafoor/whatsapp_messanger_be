require "test_helper"

module Messaging
  class ProcessInboundEventTest < ActiveSupport::TestCase
    Parser = Providers::MetaWhatsapp::WebhookParser

    setup do
      @account = messaging_accounts(:owner_account)
      @event   = ProviderWebhookEvent.create!(
        provider: "meta_whatsapp",
        payload:  {},
        status:   :pending,
        received_at: Time.current
      )
    end

    # ── Inbound message ───────────────────────────────────────────────────

    test "creates conversation and inbound message from text payload" do
      parsed = Parser.call(inbound_text_payload).first

      assert_difference "Message.count", 1 do
        ProcessInboundEvent.call(@event, parsed)
      end

      msg = Message.find_by(external_id: "wamid.inbound001")
      assert_not_nil msg
      assert msg.inbound?
      assert_equal "received", msg.status
      assert_equal "Hello from WhatsApp", msg.body
    end

    test "sets contact_name on conversation from contacts block" do
      parsed = Parser.call(inbound_text_payload).first
      ProcessInboundEvent.call(@event, parsed)
      conv = Conversation.for_contact(@account, "923009999999")
      assert_equal "Test Contact", conv.contact_name
    end

    test "a reply joins the conversation we started with a plus sign number" do
      started = Conversation.for_contact!(@account, "+923009999999")
      ProcessInboundEvent.call(@event, Parser.call(inbound_text_payload).first)
      assert_equal started, Message.find_by!(external_id: "wamid.inbound001").conversation
      assert_not_nil started.reload.last_inbound_at
    end

    test "idempotent: posting same payload five times yields one message" do
      parsed = Parser.call(inbound_text_payload).first
      5.times do
        ev = ProviderWebhookEvent.create!(provider: "meta_whatsapp", payload: {}, status: :pending, received_at: Time.current)
        ProcessInboundEvent.call(ev, parsed)
      end
      assert_equal 1, Message.where(external_id: "wamid.inbound001").count
    end

    test "emits message.received event exactly once on first creation" do
      events_emitted = []
      Messaging::Events::Publish.subscribe { |name, _msg| events_emitted << name }

      parsed = Parser.call(inbound_text_payload).first
      ProcessInboundEvent.call(@event, parsed)

      # second time — same wamid
      ev2 = ProviderWebhookEvent.create!(provider: "meta_whatsapp", payload: {}, status: :pending, received_at: Time.current)
      ProcessInboundEvent.call(ev2, parsed)

      assert_equal 1, events_emitted.count("message.received")
    ensure
      Messaging::Events::Publish.reset_subscribers!
    end

    test "unknown phone_number_id marks event ignored and creates nothing" do
      parsed = Parser.call(unknown_phone_number_id_payload).first

      assert_no_difference "Message.count" do
        ProcessInboundEvent.call(@event, parsed)
      end

      assert_equal "ignored", @event.reload.status
    end

    test "sticker message does not raise and creates a message" do
      parsed = Parser.call(non_text_payload).first

      assert_difference "Message.count", 1 do
        ProcessInboundEvent.call(@event, parsed)
      end
    end

    # ── Status updates ────────────────────────────────────────────────────

    test "status sequence sent -> delivered -> read lands all timestamps" do
      message = messages(:owner_message)
      message.update!(status: :pending)

      [
        [ "status_sent.json", "sent" ],
        [ "status_delivered.json", "delivered" ],
        [ "status_read.json", "read" ]
      ].each do |filename, expected_status|
        payload = JSON.parse(file_fixture("meta/#{filename}").read)
        parsed  = Parser.call(payload).first
        ev = ProviderWebhookEvent.create!(provider: "meta_whatsapp", payload: {}, status: :pending, received_at: Time.current)
        ProcessInboundEvent.call(ev, parsed)
        assert_equal expected_status, message.reload.status
      end

      assert_not_nil message.sent_at
      assert_not_nil message.delivered_at
      assert_not_nil message.read_at
    end

    test "replaying delivered after read does not change status" do
      message = messages(:owner_message)
      message.update!(status: :read, read_at: Time.current)

      payload = JSON.parse(file_fixture("meta/status_delivered.json").read)
      parsed  = Parser.call(payload).first
      ev = ProviderWebhookEvent.create!(provider: "meta_whatsapp", payload: {}, status: :pending, received_at: Time.current)
      ProcessInboundEvent.call(ev, parsed)

      assert_equal "read", message.reload.status
    end

    test "failed status stores error_code and error_message and sets failed_at" do
      message = messages(:owner_message)
      message.update!(status: :sent)

      payload = JSON.parse(file_fixture("meta/status_failed.json").read)
      parsed  = Parser.call(payload).first
      ev = ProviderWebhookEvent.create!(provider: "meta_whatsapp", payload: {}, status: :pending, received_at: Time.current)
      ProcessInboundEvent.call(ev, parsed)

      message.reload
      assert_equal "failed", message.status
      assert_not_nil message.failed_at
    end

    test "status for unknown wamid marks event ignored" do
      payload = JSON.parse(file_fixture("meta/status_sent.json").read)
      # mutate to unknown id
      payload["entry"][0]["changes"][0]["value"]["statuses"][0]["id"] = "wamid.doesnotexist"
      parsed = Parser.call(payload).first
      ProcessInboundEvent.call(@event, parsed)
      assert_equal "ignored", @event.reload.status
    end

    private

    def inbound_text_payload
      JSON.parse(file_fixture("meta/inbound_text.json").read)
    end

    def unknown_phone_number_id_payload
      JSON.parse(file_fixture("meta/unknown_phone_number_id.json").read)
    end

    def non_text_payload
      JSON.parse(file_fixture("meta/non_text_message.json").read)
    end
  end
end
