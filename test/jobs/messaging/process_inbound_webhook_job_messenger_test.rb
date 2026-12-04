require "test_helper"

module Messaging
  class ProcessInboundWebhookJobMessengerTest < ActiveJob::TestCase
    setup do
      base = messaging_accounts(:owner_account)
      @account = MessagingAccount.create!(
        base.attributes.except("id", "created_at", "updated_at").merge(
          "channel" => "facebook_messenger", "provider" => "meta_messenger",
          "name" => "Test Page", "phone_number" => nil, "external_number_id" => "1373297432531723"
        )
      )
    end

    def messenger_event(text: "Hello from Messenger", mid: "m_abc")
      ProviderWebhookEvent.create!(
        provider: "meta_messenger", received_at: Time.current,
        payload: {
          "object" => "page",
          "entry"  => [ { "id" => "1373297432531723", "messaging" => [ {
            "sender" => { "id" => "29602810839315" }, "recipient" => { "id" => "1373297432531723" },
            "timestamp" => 1796395655113, "message" => { "mid" => mid, "text" => text }
          } ] } ]
        }
      )
    end

    test "inbound Messenger text creates a conversation and message" do
      event = messenger_event
      ProcessInboundWebhookJob.perform_now(event.id)

      assert_equal "processed", event.reload.status
      conv = Conversation.find_by!(messaging_account: @account, contact_phone_number: "29602810839315")
      msg  = conv.messages.last
      assert_equal "Hello from Messenger", msg.body
      assert_equal "inbound", msg.direction
      assert_equal 1, conv.unread_count
    end

    test "duplicate delivery does not create a second message" do
      ProcessInboundWebhookJob.perform_now(messenger_event.id)
      assert_no_difference -> { Message.count } do
        ProcessInboundWebhookJob.perform_now(messenger_event.id)
      end
    end
  end
end
