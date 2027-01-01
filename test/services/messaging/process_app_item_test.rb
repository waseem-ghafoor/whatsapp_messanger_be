require "test_helper"

module Messaging
  # Payload shapes follow Meta's "Onboarding WhatsApp Business app users" docs.
  class ProcessAppItemTest < ActiveSupport::TestCase
    BUSINESS = "923001111111".freeze
    CUSTOMER = "923005550001".freeze

    setup do
      @account = messaging_accounts(:owner_account)
    end

    test "a message sent from the phone app appears as outbound without unread or notification" do
      events = []
      Messaging::Events::Publish.subscribe { |name, _| events << name }

      assert_difference "Message.count", 1 do
        assert_no_difference("Notification.count") { deliver("smb_message_echoes", message_echoes: [ text("wamid.echo1", from: BUSINESS, to: CUSTOMER) ]) }
      end

      message = Message.find_by!(external_id: "wamid.echo1")
      assert message.outbound?
      assert message.sent?
      assert_equal "hi", message.body
      assert_equal CUSTOMER, message.conversation.contact_phone_number
      assert_equal 0, message.conversation.unread_count
      assert_nil message.conversation.last_inbound_at
      assert_empty events
    ensure
      Messaging::Events::Publish.reset_subscribers!
    end

    test "the same echo twice is saved once" do
      2.times { deliver("smb_message_echoes", message_echoes: [ text("wamid.echo2", from: BUSINESS, to: CUSTOMER) ]) }
      assert_equal 1, Message.where(external_id: "wamid.echo2").count
    end

    test "history keeps direction, time and status and does not count as unread" do
      event = deliver("history", history: [ { metadata: { phase: 0, chunk_order: 1, progress: 50 }, threads: [
        { id: CUSTOMER, messages: [
          text("wamid.h1", from: CUSTOMER, at: 1_739_230_000).merge(history_context: { status: "read" }),
          text("wamid.h2", from: BUSINESS, at: 1_739_230_900).merge(history_context: { status: "played" })
        ] }
      ] } ])

      assert_equal "processed", event.status
      inbound  = Message.find_by!(external_id: "wamid.h1")
      outbound = Message.find_by!(external_id: "wamid.h2")
      assert_equal %w[inbound received], [ inbound.direction, inbound.status ]
      assert_equal %w[outbound read], [ outbound.direction, outbound.status ]
      assert_equal Time.zone.at(1_739_230_000), inbound.created_at
      conversation = inbound.conversation
      assert_equal outbound.created_at, conversation.last_message_at
      assert_equal 0, conversation.unread_count
      assert_nil conversation.last_inbound_at
    end

    test "one bad history message does not lose the others" do
      bad = text("wamid.bad", from: CUSTOMER)
      bad[:text] = { body: "" }
      deliver("history", history: [ { threads: [ { id: CUSTOMER, messages: [ bad, text("wamid.good", from: CUSTOMER) ] } ] } ])

      assert_nil Message.find_by(external_id: "wamid.bad")
      assert Message.find_by(external_id: "wamid.good")
    end

    test "history media replaces its placeholder" do
      deliver("history", history: [ { threads: [ { id: CUSTOMER, messages: [
        { from: BUSINESS, id: "wamid.m1", timestamp: "1739230970", type: "media_placeholder", history_context: { status: "played" } }
      ] } ] } ])
      message = Message.find_by!(external_id: "wamid.m1")
      assert message.unsupported?

      assert_enqueued_with(job: Messaging::DownloadInboundMediaJob) do
        deliver("history", message_echoes: [
          { from: BUSINESS, to: CUSTOMER, id: "wamid.m1", timestamp: "1739230970", type: "image",
            image: { caption: "Catalog", mime_type: "image/jpeg", id: "MEDIA1" } }
        ])
      end

      message.reload
      assert message.image?
      assert_equal "Catalog", message.body
      assert_equal "MEDIA1", message.message_medium.provider_media_id
    end

    test "declined history is ignored" do
      event = deliver("history", history: [ { errors: [ { code: 2_593_109, title: "off" } ] } ])
      assert_equal "ignored", event.status
    end

    test "address book names conversations but creates no contacts" do
      assert_no_difference "Contact.count" do
        deliver("smb_app_state_sync", state_sync: [
          { type: "contact", action: "add", contact: { full_name: "Ali Khan", first_name: "Ali", phone_number: "+#{CUSTOMER}" } }
        ])
      end
      deliver("smb_message_echoes", message_echoes: [ text("wamid.named", from: BUSINESS, to: CUSTOMER) ])
      assert_equal "Ali Khan", Message.find_by!(external_id: "wamid.named").conversation.contact_name

      deliver("smb_app_state_sync", state_sync: [ { type: "contact", action: "remove", contact: { phone_number: CUSTOMER } } ])
      assert_empty @account.reload.app_contact_names
    end

    test "disconnecting from the phone marks the account as not receiving" do
      deliver("account_update", event: "PARTNER_REMOVED", waba_info: { waba_id: @account.external_account_id },
                                disconnection_info: { reason: "ACCOUNT_DISCONNECTED", initiated_by: "USER" })
      @account.reload
      assert @account.error?
      assert_match "ACCOUNT_DISCONNECTED", @account.last_error
    end

    private

    def text(id, from:, to: nil, at: 1_739_230_955)
      { from: from, to: to, id: id, timestamp: at.to_s, type: "text", text: { body: "hi" } }.compact
    end

    def deliver(field, **value)
      payload = { object: "whatsapp_business_account", entry: [ { id: @account.external_account_id, changes: [ {
        field: field,
        value: { messaging_product: "whatsapp",
                 metadata: { display_phone_number: BUSINESS, phone_number_id: @account.external_number_id } }.merge(value)
      } ] } ] }
      event = ProviderWebhookEvent.create!(provider: "meta_whatsapp", payload: payload, status: :pending, received_at: Time.current)
      ProcessInboundWebhookJob.perform_now(event.id)
      event.reload
    end
  end
end
