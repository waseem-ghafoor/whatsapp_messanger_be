require "test_helper"

class Api::V1::ConversationStatusTest < ActionDispatch::IntegrationTest
  Parser = Messaging::Providers::MetaWhatsapp::WebhookParser

  setup do
    @owner = users(:owner)
    @convo = conversations(:owner_conversation)
    @account = messaging_accounts(:owner_account)
  end

  def patch_status(attrs)
    patch "/api/v1/conversations/#{@convo.id}", headers: auth_headers_for(@owner),
          params: { conversation: attrs }, as: :json
  end

  test "quick actions change status via API and record events" do
    patch_status(status: "resolved")
    assert_response :success
    assert_equal "resolved", @convo.reload.status
    assert_not_nil @convo.resolved_at

    patch_status(status: "pending")
    assert_equal "pending", @convo.reload.status
    assert_nil @convo.resolved_at

    until_time = 1.day.from_now.change(usec: 0)
    patch_status(status: "snoozed", snoozed_until: until_time.iso8601)
    assert_equal "snoozed", @convo.reload.status
    assert_in_delta until_time.to_f, @convo.snoozed_until.to_f, 1

    patch_status(status: "open")
    assert_equal "open", @convo.reload.status
    assert_nil @convo.snoozed_until
    assert_equal 4, @convo.status_events.count
  end

  test "snooze without a time is rejected" do
    patch_status(status: "snoozed")
    assert_response :unprocessable_entity
  end

  test "timeline shows who resolved" do
    patch_status(status: "resolved")
    get "/api/v1/conversations/#{@convo.id}", headers: auth_headers_for(@owner)
    ev = JSON.parse(response.body)["data"]["events"].last
    assert_equal "resolved", ev["to_status"]
    assert_equal @owner.full_name, ev["user"]["name"]
    assert ev["created_at"].present?
  end

  test "index returns status counts and filters by status" do
    @convo.resolve!(by: @owner)
    get "/api/v1/conversations", headers: auth_headers_for(@owner), params: { status: "resolved" }
    body = JSON.parse(response.body)
    counts = body["meta"]["status_counts"]
    assert_operator counts["resolved"], :>=, 1
    assert body["data"].all? { |c| c["status"] == "resolved" }
  end

  test "job reopens conversations snoozed until a past time" do
    @convo.snooze_until!(1.hour.from_now, by: @owner)
    @convo.update_columns(snoozed_until: 5.minutes.ago)
    future = Conversation.find("20000000-0000-0000-0000-000000000004")
    future.snooze_until!(1.day.from_now)

    ReopenSnoozedConversationsJob.perform_now

    assert_equal "open", @convo.reload.status
    assert_nil @convo.snoozed_until
    assert_equal "snooze_expired", @convo.status_events.order(:created_at).last.reason
    assert_equal "snoozed", future.reload.status
  end

  test "inbound message reopens a resolved conversation" do
    payload = JSON.parse(file_fixture("meta/inbound_text.json").read)
    msg = payload["entry"][0]["changes"][0]["value"]["messages"][0]
    msg["id"] = "wamid.reopen1"
    phone = msg["from"]
    convo = Conversation.create!(messaging_account: @account, contact_phone_number: phone)
    convo.snooze_until!(1.day.from_now)
    convo.resolve!
    convo.snooze_until!(1.day.from_now)

    event = ProviderWebhookEvent.create!(provider: "meta_whatsapp", payload: {}, status: :pending, received_at: Time.current)
    Messaging::ProcessInboundEvent.call(event, Parser.call(payload).first)

    convo.reload
    assert_equal "open", convo.status
    assert_nil convo.snoozed_until
  end

  test "inbound message on resolved conversation reopens it" do
    convo = Conversation.create!(messaging_account: @account, contact_phone_number: "+923001112223")
    convo.resolve!
    convo.reopen_for_inbound!
    assert_equal "open", convo.reload.status
  end

  test "bulk resolve records one event per conversation with the acting user" do
    other = conversations(:platform_api_conversation)
    patch "/api/v1/conversations/bulk_update", headers: auth_headers_for(@owner),
          params: { conversation_ids: [ @convo.id, other.id ], status: "resolved" }, as: :json
    assert_response :success
    [ @convo, other ].each do |c|
      assert_equal "resolved", c.reload.status
      evs = c.status_events.to_a
      assert_equal 1, evs.size
      assert_equal @owner.id, evs.first.user_id
    end
  end

  test "bulk snooze without a time is rejected" do
    patch "/api/v1/conversations/bulk_update", headers: auth_headers_for(@owner),
          params: { conversation_ids: [ @convo.id ], status: "snoozed" }, as: :json
    assert_response :unprocessable_entity
  end
end
