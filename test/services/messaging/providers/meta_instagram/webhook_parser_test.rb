require "test_helper"

class Messaging::Providers::MetaInstagram::WebhookParserTest < ActiveSupport::TestCase
  Parser = Messaging::Providers::MetaInstagram::WebhookParser

  def payload(message)
    { "object" => "instagram",
      "entry" => [ { "id" => "17841400000000001",
                     "messaging" => [ { "sender" => { "id" => "IGSID1" },
                                        "recipient" => { "id" => "17841400000000001" },
                                        "timestamp" => 1_700_000_000_000,
                                        "message" => message } ] } ] }
  end

  test "text message yields the shared ParsedMessage struct" do
    item = Parser.call(payload("mid" => "m1", "text" => "hi")).first
    assert_instance_of Messaging::Providers::BaseWebhookParser::ParsedMessage, item
    assert_equal "17841400000000001", item.account_phone_number_id
    assert_equal "IGSID1", item.from_phone
    assert_equal "m1", item.wamid
    assert_equal "text", item.type
    assert_equal "hi", item.body
  end

  test "attachments are mapped to media types with a url" do
    { "image" => "image", "audio" => "audio", "video" => "video", "file" => "document" }.each do |ig, ours|
      msg  = { "mid" => "m-#{ig}", "attachments" => [ { "type" => ig, "payload" => { "url" => "https://cdn/x" } } ] }
      item = Parser.call(payload(msg)).first
      assert_equal ours, item.type
      assert_equal "https://cdn/x", item.raw_message.dig(ours, "url")
    end
  end

  test "echoes and deleted messages are skipped" do
    assert_empty Parser.call(payload("mid" => "m2", "text" => "x", "is_echo" => true))
    assert_empty Parser.call(payload("mid" => "m3", "is_deleted" => true))
  end
end
