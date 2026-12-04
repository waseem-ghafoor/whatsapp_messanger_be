require "test_helper"

module Messaging
  module Providers
    module MetaMessenger
      class WebhookParserTest < ActiveSupport::TestCase
        def payload(message)
          {
            "object" => "page",
            "entry"  => [ {
              "id" => "1373297432531723",
              "messaging" => [ {
                "sender"    => { "id" => "29602810839315" },
                "recipient" => { "id" => "1373297432531723" },
                "timestamp" => 1796395655113,
                "message"   => message
              } ]
            } ]
          }
        end

        test "text message maps to the shared ParsedMessage" do
          items = WebhookParser.call(payload("mid" => "m_1", "text" => "Hello"))
          assert_equal 1, items.size
          msg = items.first
          assert_instance_of BaseWebhookParser::ParsedMessage, msg
          assert_equal "1373297432531723", msg.account_phone_number_id
          assert_equal "m_1", msg.wamid
          assert_equal "29602810839315", msg.from_phone
          assert_equal "text", msg.type
          assert_equal "Hello", msg.body
        end

        test "file attachment maps to document with url" do
          msg = WebhookParser.call(payload("mid" => "m_2", "attachments" => [ { "type" => "file", "payload" => { "url" => "https://x/f.pdf" } } ])).first
          assert_equal "document", msg.type
          assert_equal "https://x/f.pdf", msg.raw_message.dig("document", "url")
        end

        test "echoes of our own messages are skipped" do
          assert_empty WebhookParser.call(payload("mid" => "m_3", "text" => "hi", "is_echo" => true))
        end
      end
    end
  end
end
