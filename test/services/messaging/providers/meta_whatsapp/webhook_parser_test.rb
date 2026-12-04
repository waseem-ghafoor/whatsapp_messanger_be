require "test_helper"

module Messaging
  module Providers
    module MetaWhatsapp
      class WebhookParserTest < ActiveSupport::TestCase
        def parse(filename)
          payload = JSON.parse(file_fixture("meta/#{filename}").read)
          WebhookParser.call(payload)
        end

        test "inbound text message is parsed correctly" do
          items = parse("inbound_text.json")
          assert_equal 1, items.size
          msg = items.first
          assert_instance_of WebhookParser::ParsedMessage, msg
          assert_equal "111111111111111", msg.account_phone_number_id
          assert_equal "wamid.inbound001", msg.wamid
          assert_equal "923009999999", msg.from_phone
          assert_equal "text", msg.type
          assert_equal "Hello from WhatsApp", msg.body
          assert_equal "Test Contact", msg.contact_name
        end

        test "status sent is parsed correctly" do
          items = parse("status_sent.json")
          assert_equal 1, items.size
          s = items.first
          assert_instance_of WebhookParser::ParsedStatus, s
          assert_equal "wamid.owner001", s.wamid
          assert_equal "sent", s.status
          assert_nil s.error
        end

        test "status failed includes error info" do
          items = parse("status_failed.json")
          s = items.first
          assert_equal "failed", s.status
          assert_not_nil s.error
          assert_equal 131026, s.error[:code]
        end

        test "unknown phone_number_id payload still parses items" do
          items = parse("unknown_phone_number_id.json")
          assert_equal 1, items.size
          assert_instance_of WebhookParser::ParsedMessage, items.first
          assert_equal "999999999999999", items.first.account_phone_number_id
        end

        test "multi-entry batch returns all items" do
          items = parse("multi_entry.json")
          assert_equal 2, items.size
          assert_instance_of WebhookParser::ParsedMessage, items.first
          assert_instance_of WebhookParser::ParsedStatus,  items.last
        end

        test "non-text message returns ParsedMessage with sticker type" do
          items = parse("non_text_message.json")
          assert_equal 1, items.size
          msg = items.first
          assert_instance_of WebhookParser::ParsedMessage, msg
          assert_equal "sticker", msg.type
          assert_nil msg.body
        end

        test "empty payload returns empty array" do
          items = WebhookParser.call({})
          assert_empty items
        end
      end
    end
  end
end
