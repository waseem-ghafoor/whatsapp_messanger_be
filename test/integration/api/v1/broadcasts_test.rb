require "test_helper"

# WA-019: marketing broadcasts with Meta-approved templates.
class Api::V1::BroadcastsTest < ActionDispatch::IntegrationTest
  Parser = Messaging::Providers::MetaWhatsapp::WebhookParser

  setup do
    @owner    = users(:owner)
    @org      = organizations(:owner_org)
    @account  = messaging_accounts(:owner_account)
    @approved = message_templates(:approved_template) # "Welcome {{1}}!", marketing
    @draft    = message_templates(:draft_template)
    MessagingAccount.any_instance.stubs(:sendable?).returns(true)
  end

  def make_contacts(count, opted_in: true, tags: [])
    @seq ||= 0
    Array.new(count) do |i|
      @seq += 1
      @org.contacts.create!(
        name: "Customer #{i}", phone_number: format("+92300%07d", 2_000_000 + @seq),
        opted_in: opted_in, tags: tags
      )
    end
  end

  def create_broadcast(template: @approved, audience: { type: "all" }, mapping: nil)
    mapping ||= { body: [ { source: "contact.name", fallback: "there" } ] }
    post "/api/v1/broadcasts", headers: auth_headers_for(@owner), as: :json, params: {
      broadcast: {
        name: "Winter sale", messaging_account_id: @account.id,
        message_template_id: template.id, template_params: mapping, audience: audience
      }
    }
    assert_response :created, response.body
    Broadcast.find(json_body["data"]["id"])
  end

  def launch(broadcast, scheduled_at: nil)
    post "/api/v1/broadcasts/#{broadcast.id}/launch", headers: auth_headers_for(@owner),
         params: { scheduled_at: scheduled_at }, as: :json
  end

  def run_until_done(broadcast)
    10.times { break if Broadcasts::SendBatch.call(broadcast) == :done }
  end

  def template_event(status)
    event = ProviderWebhookEvent.create!(provider: "meta_whatsapp", payload: "{}", status: :pending, received_at: Time.current)
    parsed = Parser::ParsedTemplateUpdate.new(
      waba_id: "222222222222222", template_id: @approved.provider_id, template_name: @approved.name,
      event: :status, status: status, quality_score: nil, rejection_reason: nil,
      new_category: nil, previous_category: nil, components: nil
    )
    Messaging::ProcessInboundEvent.call(event, parsed)
  end

  test "sends an approved marketing template to 100 contacts with per-contact variables" do
    make_contacts(100)
    broadcast = create_broadcast
    assert_equal 100, broadcast.total_recipients

    launch(broadcast)
    assert_response :success, response.body
    assert_equal "running", broadcast.reload.status
    assert_enqueued_with(job: BroadcastsSendBatchJob, args: [ broadcast.id ])

    run_until_done(broadcast)

    broadcast.reload
    assert_equal "completed", broadcast.status
    assert_equal 100, broadcast.broadcast_recipients.queued.count
    assert_equal 100, broadcast.broadcast_recipients.where.not(message_id: nil).count

    message = broadcast.broadcast_recipients.joins(:contact).find_by(contacts: { name: "Customer 42" }).message
    tpl = message.payload["template"]
    assert_equal "welcome_msg", tpl["name"]
    assert_equal "Customer 42", tpl["components"].first["parameters"].first["text"]
  end

  test "delivery and read webhooks roll up into broadcast counters" do
    make_contacts(3)
    broadcast = create_broadcast
    launch(broadcast)
    run_until_done(broadcast)

    m1, m2, m3 = broadcast.broadcast_recipients.order(:created_at).map(&:message)
    m1.apply_status!(:sent, occurred_at: Time.current)
    m1.apply_status!(:delivered, occurred_at: Time.current)
    m1.apply_status!(:read, occurred_at: Time.current)
    m2.apply_status!(:sent, occurred_at: Time.current)
    m2.apply_status!(:delivered, occurred_at: Time.current)
    m3.apply_status!(:failed, occurred_at: Time.current, error: { code: "131049", message: "ecosystem limit" })

    broadcast.reload
    assert_equal 2, broadcast.sent_count
    assert_equal 2, broadcast.delivered_count
    assert_equal 1, broadcast.read_count
    assert_equal 1, broadcast.failed_count
    assert_equal "ecosystem limit", m3.broadcast_recipient.reload.error_message
  end

  test "launch is refused while the template is not approved by Meta" do
    make_contacts(2)
    broadcast = create_broadcast(template: @draft)
    launch(broadcast)
    assert_response :unprocessable_entity
    assert_match(/Meta must approve/, json_body["message"])
    assert_equal "draft", broadcast.reload.status
  end

  test "launch is refused for a non-marketing template" do
    @approved.update!(category: "utility")
    make_contacts(1)
    launch(create_broadcast)
    assert_response :unprocessable_entity
    assert_match(/MARKETING/, json_body["message"])
  end

  test "launch is refused when a template variable is not mapped" do
    make_contacts(1)
    launch(create_broadcast(mapping: {}))
    assert_response :unprocessable_entity
    assert_match(/\{\{1\}\} is not mapped/, json_body["message"])
  end

  test "opted-out contacts are never recipients, and late opt-outs are skipped at send time" do
    make_contacts(3)
    make_contacts(2, opted_in: false)
    broadcast = create_broadcast
    assert_equal 3, broadcast.total_recipients

    late = broadcast.contacts.first
    late.opt_out!
    launch(broadcast)
    run_until_done(broadcast)

    broadcast.reload
    assert_equal 1, broadcast.skipped_count
    assert_equal "skipped", broadcast.broadcast_recipients.find_by(contact: late).status
    assert_nil broadcast.broadcast_recipients.find_by(contact: late).message_id
  end

  test "tag audience selects only tagged contacts" do
    make_contacts(2, tags: [ "vip" ])
    make_contacts(3)
    broadcast = create_broadcast(audience: { type: "tags", tags: [ "vip" ] })
    assert_equal 2, broadcast.total_recipients
  end

  test "audience preview counts opted-in and opted-out contacts for top-level JSON" do
    make_contacts(2, tags: [ "vip" ])
    make_contacts(1, opted_in: false, tags: [ "vip" ])
    make_contacts(4)
    post "/api/v1/broadcasts/audience_preview", headers: auth_headers_for(@owner), as: :json,
         params: { audience: { type: "tags", tags: [ "vip" ] } }
    assert_response :success
    assert_equal({ "opted_in" => 2, "opted_out" => 1 }, json_body["data"])
  end

  test "a scheduled broadcast starts only when due" do
    make_contacts(1)
    broadcast = create_broadcast
    launch(broadcast, scheduled_at: 2.hours.from_now.iso8601)
    assert_response :success
    assert_equal "scheduled", broadcast.reload.status

    BroadcastsDispatchJob.perform_now
    assert_equal "scheduled", broadcast.reload.status

    travel 3.hours do
      BroadcastsDispatchJob.perform_now
      assert_equal "running", broadcast.reload.status
    end
  end

  test "a PAUSED template webhook pauses the run and resume continues where it stopped" do
    make_contacts(120)
    broadcast = create_broadcast
    launch(broadcast)
    Broadcasts::SendBatch.call(broadcast) # first 50

    template_event("PAUSED")
    assert_equal "paused", broadcast.reload.status
    assert_match(/paused/, broadcast.pause_reason)
    assert_equal :done, Broadcasts::SendBatch.call(broadcast)
    assert_equal 70, broadcast.broadcast_recipients.pending.count

    post "/api/v1/broadcasts/#{broadcast.id}/resume", headers: auth_headers_for(@owner), as: :json
    assert_response :unprocessable_entity # still paused at Meta

    template_event("APPROVED")
    post "/api/v1/broadcasts/#{broadcast.id}/resume", headers: auth_headers_for(@owner), as: :json
    assert_response :success, response.body
    run_until_done(broadcast)

    assert_equal "completed", broadcast.reload.status
    assert_equal 120, broadcast.broadcast_recipients.queued.count
    assert_equal 120, Message.where(id: broadcast.broadcast_recipients.select(:message_id)).count
  end

  test "overlapping batches never message a contact twice" do
    make_contacts(10)
    broadcast = create_broadcast
    launch(broadcast)
    Broadcasts::SendBatch.call(broadcast)
    Broadcasts::SendBatch.call(broadcast.reload.tap { |b| b.update_columns(status: "running") })
    assert_equal 10, Message.where(id: broadcast.broadcast_recipients.select(:message_id)).count
    assert_equal 10, Message.where(to_phone_number: broadcast.contacts.select(:phone_number)).count
  end

  test "another organization's account, template and contacts cannot be used" do
    intruder_contact = organizations(:intruder_org).contacts.create!(name: "X", phone_number: "+923009999999")
    post "/api/v1/broadcasts", headers: auth_headers_for(@owner), as: :json, params: {
      broadcast: { name: "x", messaging_account_id: messaging_accounts(:intruder_account).id }
    }
    assert_response :not_found

    broadcast = create_broadcast(audience: { type: "contacts", contact_ids: [ intruder_contact.id ] })
    assert_equal 0, broadcast.total_recipients

    get "/api/v1/broadcasts/#{broadcast.id}", headers: auth_headers_for(users(:intruder))
    assert_response :not_found
  end

  test "preview renders the body for a recipient" do
    make_contacts(1)
    broadcast = create_broadcast
    post "/api/v1/broadcasts/#{broadcast.id}/preview", headers: auth_headers_for(@owner), as: :json
    assert_response :success
    assert_equal "Welcome Customer 0!", json_body["data"]["body"]
  end
end
