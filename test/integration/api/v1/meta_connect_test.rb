require "test_helper"

class Api::V1::MetaConnectTest < ActionDispatch::IntegrationTest
  PAGE_ID    = "900000000000001".freeze
  PAGE2_ID   = "900000000000002".freeze
  IG_ID      = "178400000000001".freeze
  PAGE_TOKEN = "PAGE_TOKEN_1".freeze
  LONG_TOKEN = "LONG_USER_TOKEN".freeze

  setup do
    ENV["META_GRAPH_API_VERSION"] ||= "v19.0"
    ENV["META_APP_ID"]            ||= "TEST_APP_ID"
    ENV["META_APP_SECRET"]        ||= "TEST_APP_SECRET"

    @owner    = users(:owner)
    @intruder = users(:intruder)

    json = { "Content-Type" => "application/json" }

    stub_request(:get, %r{graph.facebook.com/v[\d.]+/oauth/access_token.*code=GOOD_CODE})
      .to_return(status: 200, headers: json, body: { access_token: "SHORT_USER_TOKEN" }.to_json)
    stub_request(:get, %r{graph.facebook.com/v[\d.]+/oauth/access_token.*code=BAD_CODE})
      .to_return(status: 400, headers: json, body: { error: { message: "Invalid verification code", code: 100 } }.to_json)
    stub_request(:get, %r{graph.facebook.com/v[\d.]+/oauth/access_token.*grant_type=fb_exchange_token})
      .to_return(status: 200, headers: json, body: { access_token: LONG_TOKEN, expires_in: 5_184_000 }.to_json)

    @pages_stub = stub_request(:get, %r{graph.facebook.com/v[\d.]+/me/accounts})
      .with(headers: { "Authorization" => "Bearer #{LONG_TOKEN}" })
      .to_return(status: 200, headers: json, body: {
        data: [
          { id: PAGE_ID, name: "Acme Bakery", access_token: PAGE_TOKEN,
            instagram_business_account: { id: IG_ID, username: "acmebakery", name: "Acme" } },
          { id: PAGE2_ID, name: "No IG Page", access_token: "PAGE_TOKEN_2" }
        ]
      }.to_json)

    # Messenger + Instagram connection checks
    stub_request(:get, %r{graph.facebook.com/v[\d.]+/#{PAGE_ID}\?})
      .to_return(status: 200, headers: json, body: { id: PAGE_ID, name: "Acme Bakery" }.to_json)
    stub_request(:get, %r{graph.facebook.com/v[\d.]+/#{IG_ID}\?})
      .to_return(status: 200, headers: json, body: { id: IG_ID, name: "Acme", username: "acmebakery" }.to_json)

    @subscribe_stub = stub_request(:post, %r{graph.facebook.com/v[\d.]+/#{PAGE_ID}/subscribed_apps})
      .with(headers: { "Authorization" => "Bearer #{PAGE_TOKEN}" })
      .to_return(status: 200, headers: json, body: { success: true }.to_json)
  end

  def start_session(user = @owner)
    post "/api/v1/meta_connect/sessions", params: { code: "GOOD_CODE" }, headers: auth_headers_for(user), as: :json
    assert_response :ok
    json_body["data"]
  end

  def connect(session, channel, page_ids, user = @owner)
    post "/api/v1/meta_connect/pages",
         params: { session: session, channel: channel, page_ids: page_ids },
         headers: auth_headers_for(user), as: :json
  end

  test "settings requires auth and never exposes the app secret" do
    get "/api/v1/meta_connect/settings"
    assert_response :unauthorized

    get "/api/v1/meta_connect/settings", params: { channel: "instagram" }, headers: auth_headers_for(@owner)
    assert_response :ok
    data = json_body["data"]
    assert_equal ENV["META_APP_ID"], data["app_id"]
    assert_includes data["scopes"], "instagram_manage_messages"
    refute_includes response.body, ENV["META_APP_SECRET"]
  end

  test "session lists pages without leaking tokens" do
    data = start_session
    assert data["session"].present?
    assert_equal [ PAGE_ID, PAGE2_ID ], data["pages"].map { |p| p["id"] }
    assert_equal "acmebakery", data["pages"].first.dig("instagram", "username")
    refute_includes response.body, PAGE_TOKEN
    refute_includes response.body, LONG_TOKEN
  end

  test "session from an FB.login access token skips the code exchange" do
    post "/api/v1/meta_connect/sessions", params: { access_token: "SDK_USER_TOKEN" },
                                          headers: auth_headers_for(@owner), as: :json
    assert_response :success
    assert_equal [ PAGE_ID, PAGE2_ID ], json_body.dig("data", "pages").map { |p| p["id"] }
    assert_requested :get, %r{oauth/access_token.*fb_exchange_token=SDK_USER_TOKEN}
    assert_not_requested :get, %r{oauth/access_token\?.*code=}
    refute_includes response.body, LONG_TOKEN
  end

  test "session without a code or token is rejected" do
    post "/api/v1/meta_connect/sessions", params: {}, headers: auth_headers_for(@owner), as: :json
    assert_response :unprocessable_entity
    assert_equal "MISSING_CODE", json_body.dig("errors", "code")
  end

  test "session with an invalid code returns an error" do
    post "/api/v1/meta_connect/sessions", params: { code: "BAD_CODE" }, headers: auth_headers_for(@owner), as: :json
    assert_response :unprocessable_entity
    assert_equal "META_API_ERROR", json_body.dig("errors", "code")
  end

  test "connects a Messenger page and subscribes it to webhooks" do
    session = start_session["session"]

    assert_difference -> { MessagingAccount.facebook_messenger.count }, 1 do
      connect(session, "facebook_messenger", [ PAGE_ID ])
    end
    assert_response :ok

    result = json_body["data"].first
    assert result["ok"], result["error"]
    account = MessagingAccount.find(result.dig("account", "id"))
    assert_equal "connected",  account.status
    assert_equal "Acme Bakery", account.name
    assert_equal PAGE_ID,      account.external_number_id
    assert_equal organizations(:owner_org).id, account.organization_id
    assert_equal PAGE_TOKEN,   JSON.parse(account.credentials)["access_token"]
    assert_requested @subscribe_stub
  end

  test "connects an Instagram account linked to the page" do
    session = start_session["session"]
    connect(session, "instagram", [ PAGE_ID ])
    assert_response :ok

    result = json_body["data"].first
    assert result["ok"], result["error"]
    account = MessagingAccount.find(result.dig("account", "id"))
    assert_equal "meta_instagram", account.provider
    assert_equal IG_ID,            account.external_number_id
    assert_equal IG_ID,            JSON.parse(account.credentials)["instagram_account_id"]
  end

  test "instagram connect reports pages without a linked IG account" do
    session = start_session["session"]
    connect(session, "instagram", [ PAGE2_ID ])
    assert_response :ok
    result = json_body["data"].first
    refute result["ok"]
    assert_match(/Instagram/, result["error"])
  end

  test "page ids the customer does not manage are rejected" do
    session = start_session["session"]
    assert_no_difference -> { MessagingAccount.count } do
      connect(session, "facebook_messenger", [ "123456" ])
    end
    refute json_body["data"].first["ok"]
  end

  test "a session issued to one user cannot be used by another" do
    session = start_session(@owner)["session"]
    connect(session, "facebook_messenger", [ PAGE_ID ], @intruder)
    assert_response :unprocessable_entity
    assert_equal "SESSION_EXPIRED", json_body.dig("errors", "code")
  end

  test "a tampered session is rejected" do
    connect("not-a-real-session", "facebook_messenger", [ PAGE_ID ])
    assert_response :unprocessable_entity
    assert_equal "SESSION_EXPIRED", json_body.dig("errors", "code")
  end

  test "reconnecting a disconnected page refreshes it instead of duplicating" do
    session = start_session["session"]
    connect(session, "facebook_messenger", [ PAGE_ID ])
    account = MessagingAccount.find(json_body["data"].first.dig("account", "id"))
    account.update!(status: :disconnected, credentials: nil)

    assert_no_difference -> { MessagingAccount.count } do
      connect(start_session["session"], "facebook_messenger", [ PAGE_ID ])
    end
    assert json_body["data"].first["ok"]
    assert_equal "connected", account.reload.status
    assert_equal PAGE_TOKEN, JSON.parse(account.credentials)["access_token"]
  end

  test "a page connected by another organization is not taken over" do
    session = start_session(@intruder)["session"]
    connect(session, "facebook_messenger", [ PAGE_ID ], @intruder)
    intruder_account_id = json_body["data"].first.dig("account", "id")

    connect(start_session(@owner)["session"], "facebook_messenger", [ PAGE_ID ])
    result = json_body["data"].first
    refute result["ok"]
    assert_equal organizations(:intruder_org).id, MessagingAccount.find(intruder_account_id).organization_id
  end

  test "webhook subscription failure keeps the account but flags it" do
    stub_request(:post, %r{graph.facebook.com/v[\d.]+/#{PAGE_ID}/subscribed_apps})
      .to_return(status: 400, headers: { "Content-Type" => "application/json" },
                 body: { error: { message: "Permission denied", code: 200 } }.to_json)

    connect(start_session["session"], "facebook_messenger", [ PAGE_ID ])
    result = json_body["data"].first
    assert result["ok"]
    assert_equal "failing", MessagingAccount.find(result.dig("account", "id")).webhook_status
  end

  private

  def json_body
    JSON.parse(response.body)
  end
end
