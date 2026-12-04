require "test_helper"

# Unified inbox: the conversation list can be narrowed to one channel and
# always reports per-channel totals so the switcher can badge every channel.
class Api::V1::ConversationsChannelTest < ActionDispatch::IntegrationTest
  setup do
    @owner   = users(:owner)
    @wa_acct = messaging_accounts(:owner_account)

    @messenger_acct = MessagingAccount.create!(
      user: @owner, organization_id: @wa_acct.organization_id,
      channel: "facebook_messenger", provider: "meta_messenger",
      name: "Owner Page", external_number_id: "999000111", status: :connected
    )
    @messenger_conv = Conversation.create!(
      messaging_account: @messenger_acct, contact_phone_number: "psid-123",
      contact_name: "Messenger Person", unread_count: 4, last_message_at: Time.current
    )
  end

  test "index includes channel on every conversation" do
    get "/api/v1/conversations", headers: auth_headers_for(@owner)
    assert_response :ok

    by_id = json_body["data"].index_by { |c| c["id"] }
    assert_equal "facebook_messenger", by_id[@messenger_conv.id]["channel"]
    assert_equal "whatsapp", by_id[conversations(:owner_conversation).id]["channel"]
  end

  test "channel filter returns only that channel's conversations" do
    get "/api/v1/conversations", params: { channel: "facebook_messenger" }, headers: auth_headers_for(@owner)
    assert_response :ok

    assert_equal [ @messenger_conv.id ], json_body["data"].map { |c| c["id"] }
  end

  test "channel stats count every channel regardless of the filter" do
    get "/api/v1/conversations", params: { channel: "telegram" }, headers: auth_headers_for(@owner)
    assert_response :ok

    stats = json_body.dig("meta", "channels")
    assert_equal({ "conversations" => 1, "unread" => 4 }, stats["facebook_messenger"])
    assert_equal({ "conversations" => 0, "unread" => 0 }, stats["telegram"])
    assert_operator stats.dig("whatsapp", "conversations"), :>=, 1
    assert_equal [], json_body["data"]
  end

  test "channel stats exclude other organizations" do
    get "/api/v1/conversations", headers: auth_headers_for(users(:intruder))
    assert_response :ok

    assert_equal 0, json_body.dig("meta", "channels", "facebook_messenger", "conversations")
  end

  test "unknown channel is rejected" do
    get "/api/v1/conversations", params: { channel: "myspace" }, headers: auth_headers_for(@owner)
    assert_response :unprocessable_entity
  end

  test "show includes channel" do
    get "/api/v1/conversations/#{@messenger_conv.id}", headers: auth_headers_for(@owner)
    assert_response :ok
    assert_equal "facebook_messenger", json_body.dig("data", "meta", "channel")
  end
end
