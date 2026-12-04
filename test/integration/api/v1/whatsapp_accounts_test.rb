require "test_helper"

class Api::V1::WhatsappAccountsTest < ActionDispatch::IntegrationTest
  setup do
    ENV["META_GRAPH_API_VERSION"] ||= "v19.0"
    @owner    = users(:owner)
    @intruder = users(:intruder)
    @account  = messaging_accounts(:owner_account)

    stub_meta_phone_number("111111111111111",
                           verified_name: "Owner Biz",
                           display_phone_number: "+923001111111")
    stub_meta_waba("222222222222222")
  end

  # ── Index ───────────────────────────────────────────────────────────────────

  test "GET index requires auth" do
    get "/api/v1/whatsapp_accounts"
    assert_response :unauthorized
  end

  test "GET index returns only owner accounts" do
    get "/api/v1/whatsapp_accounts", headers: auth_headers_for(@owner)
    assert_response :ok
    ids = json_body["data"].map { |a| a["id"] }
    assert_includes     ids, @account.id
    assert_not_includes ids, messaging_accounts(:intruder_account).id
  end

  # ── Show ────────────────────────────────────────────────────────────────────

  test "GET show returns account without credentials" do
    get "/api/v1/whatsapp_accounts/#{@account.id}", headers: auth_headers_for(@owner)
    assert_response :ok
    refute json_body["data"].key?("credentials")
  end

  test "GET show returns 403 for intruder" do
    get "/api/v1/whatsapp_accounts/#{@account.id}", headers: auth_headers_for(@intruder)
    assert_response :forbidden
  end

  # ── Create ──────────────────────────────────────────────────────────────────

  test "POST create connects a new account" do
    stub_meta_phone_number("NEWPNID99",
                           verified_name: "New Biz",
                           display_phone_number: "+923009000001")
    stub_meta_waba("NEWWABAID99")

    payload = {
      whatsapp_account: {
        name: "New Account",
        credentials: {
          access_token:        "tok",
          phone_number_id:     "NEWPNID99",
          business_account_id: "NEWWABAID99",
          app_id:              "APPID99"
        }
      }
    }

    assert_difference "MessagingAccount.count", 1 do
      post "/api/v1/whatsapp_accounts", params: payload, headers: auth_headers_for(@owner)
    end
    assert_response :created
    refute json_body["data"].key?("credentials")
    assert_equal "connected", json_body["data"]["status"]
  end

  # ── Update ──────────────────────────────────────────────────────────────────

  test "PATCH update changes account name" do
    patch "/api/v1/whatsapp_accounts/#{@account.id}",
          params:  { whatsapp_account: { name: "Renamed" } },
          headers: auth_headers_for(@owner)
    assert_response :ok
    assert_equal "Renamed", @account.reload.name
  end

  # ── Destroy (disconnect) ────────────────────────────────────────────────────

  test "DELETE destroy disconnects account, retains messages" do
    msg_count = @account.messages.count

    delete "/api/v1/whatsapp_accounts/#{@account.id}", headers: auth_headers_for(@owner)
    assert_response :ok

    @account.reload
    assert_equal "disconnected", @account.status
    assert_nil @account.credentials
    assert_equal msg_count, @account.messages.count
  end

  # ── Send message ────────────────────────────────────────────────────────────

  test "POST messages creates pending message and enqueues job" do
    assert_enqueued_with(job: Messaging::SendMessageJob) do
      post "/api/v1/whatsapp_accounts/#{@account.id}/messages",
           params:  { message: { to: "+923009000002", type: "text", text: { body: "Hello platform" } } },
           headers: auth_headers_for(@owner)
    end
    assert_response :created
    assert_equal "pending", json_body["data"]["status"]
    refute json_body.to_s.include?("credentials")
  end

  test "POST messages from disconnected account returns error before creating row" do
    @account.update!(status: :disconnected)

    assert_no_difference "Message.count" do
      post "/api/v1/whatsapp_accounts/#{@account.id}/messages",
           params:  { message: { to: "+923009000003", type: "text", text: { body: "Hi" } } },
           headers: auth_headers_for(@owner)
    end
    assert_response :unprocessable_entity
  end

  test "POST messages from intruder account returns 403" do
    post "/api/v1/whatsapp_accounts/#{@account.id}/messages",
         params:  { message: { to: "+923009000004", type: "text", text: { body: "Hi" } } },
         headers: auth_headers_for(@intruder)
    assert_response :forbidden
  end

  private

  def stub_meta_phone_number(phone_number_id, verified_name:, display_phone_number:)
    stub_request(:get, /graph.facebook.com.*#{phone_number_id}\?/)
      .to_return(
        status:  200,
        body:    { verified_name: verified_name, display_phone_number: display_phone_number, quality_rating: "GREEN" }.to_json,
        headers: { "Content-Type" => "application/json" }
      )
  end

  def stub_meta_waba(waba_id)
    stub_request(:get, /graph.facebook.com.*#{waba_id}$/)
      .to_return(
        status:  200,
        body:    { id: waba_id, name: "Test WABA" }.to_json,
        headers: { "Content-Type" => "application/json" }
      )
  end

  def json_body
    JSON.parse(response.body)
  end
end
