require "test_helper"

module Messaging
  module Providers
    module ThreeSixtyDialog
      class WebhookParserTest < ActiveSupport::TestCase
        def parse(filename)
          payload = JSON.parse(file_fixture("three_sixty_dialog/#{filename}").read)
          WebhookParser.call(payload)
        end

        test "inbound text message is parsed correctly" do
          items = parse("inbound_text.json")
          assert_equal 1, items.size
          msg = items.first
          assert_instance_of WebhookParser::ParsedMessage, msg
          assert_equal "222222222222222", msg.account_phone_number_id
          assert_equal "wamid.360inbound001", msg.wamid
          assert_equal "923008888888", msg.from_phone
          assert_equal "text", msg.type
          assert_equal "Hello from 360dialog", msg.body
          assert_equal "360 Test Contact", msg.contact_name
        end

        test "status delivered is parsed and mapped correctly" do
          items = parse("status_delivered.json")
          assert_equal 1, items.size
          s = items.first
          assert_instance_of WebhookParser::ParsedStatus, s
          assert_equal "wamid.360owner001", s.wamid
          assert_equal "delivered", s.status
          assert_nil s.error
        end

        test "status failed includes error info and is mapped correctly" do
          items = parse("status_failed.json")
          assert_equal 1, items.size
          s = items.first
          assert_equal "failed", s.status
          assert_not_nil s.error
          assert_equal 131026, s.error[:code]
        end

        test "empty payload returns empty array" do
          items = WebhookParser.call({})
          assert_equal [], items
        end

        test "STATUS_MAP covers expected 360dialog status names" do
          %w[sent delivered read failed].each do |name|
            assert_equal name, WebhookParser::STATUS_MAP[name],
                         "STATUS_MAP missing or mis-mapping #{name}"
          end
        end
      end
    end
  end
end
