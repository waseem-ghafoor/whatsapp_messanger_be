require "test_helper"

class Api::V1::EmbeddedSignupNumbersTest < ActionDispatch::IntegrationTest
  setup do
    ENV["META_GRAPH_API_VERSION"] ||= "v19.0"
    ENV["META_APP_ID"]            ||= "TEST_APP_ID"
    ENV["META_APP_SECRET"]        ||= "TEST_APP_SECRET"
  end

  test "POST embedded_signup/numbers lists the numbers the token was granted" do
    stub_request(:get, /graph.facebook.com.*debug_token/)
      .to_return(status: 200, headers: { "Content-Type" => "application/json" }, body: {
        data: { granular_scopes: [ { scope: "whatsapp_business_management", target_ids: [ "WABA1" ] } ] }
      }.to_json)
    stub_request(:get, /graph.facebook.com.*WABA1\?/)
      .to_return(status: 200, headers: { "Content-Type" => "application/json" }, body: { name: "My WABA" }.to_json)
    stub_request(:get, /graph.facebook.com.*WABA1\/phone_numbers/)
      .to_return(status: 200, headers: { "Content-Type" => "application/json" },
                 body: { data: [ { id: "PN1", display_phone_number: "+92 300 1234567", verified_name: "Biz" } ] }.to_json)

    post "/api/v1/whatsapp_accounts/embedded_signup/numbers.json",
         params:  { embedded_signup: { access_token: "USER_TOKEN" } }.to_json,
         headers: auth_headers_for(users(:owner)).merge("Content-Type" => "application/json")

    assert_response :ok
    assert_equal [ { "waba_id" => "WABA1", "waba_name" => "My WABA" } ], json_body["data"]["wabas"]
    number = json_body["data"]["numbers"].sole
    assert_equal "PN1", number["phone_number_id"]
    assert_equal "WABA1", number["waba_id"]
    assert_equal "My WABA", number["waba_name"]
    assert_equal false, number["test_number"]
  end

  test "POST embedded_signup/numbers requires a token" do
    post "/api/v1/whatsapp_accounts/embedded_signup/numbers.json",
         params:  { embedded_signup: { access_token: "" } }.to_json,
         headers: auth_headers_for(users(:owner)).merge("Content-Type" => "application/json")

    assert_response :unprocessable_entity
  end

  test "POST embedded_signup/numbers requires auth" do
    post "/api/v1/whatsapp_accounts/embedded_signup/numbers.json",
         params:  { embedded_signup: { access_token: "x" } }.to_json,
         headers: { "Content-Type" => "application/json" }
    assert_response :unauthorized
  end

  test "adding a new number creates it on the WABA and sends the code" do
    create = stub_request(:post, %r{graph.facebook.com/.+/WABA1/phone_numbers})
      .with(body: { cc: "92", phone_number: "3001234567", verified_name: "My Biz" }.to_json)
      .to_return(status: 200, headers: { "Content-Type" => "application/json" }, body: { id: "NEWPN" }.to_json)
    code = stub_request(:post, %r{graph.facebook.com/.+/NEWPN/request_code})
      .with(body: { code_method: "VOICE", language: "en_US" }.to_json)
      .to_return(status: 200, headers: { "Content-Type" => "application/json" }, body: { success: true }.to_json)

    post "/api/v1/whatsapp_accounts/embedded_signup/phone_numbers.json",
         params:  { embedded_signup: { access_token: "USER_TOKEN", waba_id: "WABA1", cc: "+92",
                                       phone_number: "300 123-4567", verified_name: "My Biz", code_method: "voice" } }.to_json,
         headers: json_headers

    assert_response :ok
    assert_equal "NEWPN", json_body["data"]["phone_number_id"]
    assert_requested create
    assert_requested code
  end

  test "Meta's reason is shown when the number can't be added" do
    stub_request(:post, %r{graph.facebook.com/.+/WABA1/phone_numbers})
      .to_return(status: 400, headers: { "Content-Type" => "application/json" },
                 body: { error: { message: "(#100) Invalid parameter", error_user_msg: "Phone number limit reached for this business." } }.to_json)

    post "/api/v1/whatsapp_accounts/embedded_signup/phone_numbers.json",
         params:  { embedded_signup: { access_token: "USER_TOKEN", waba_id: "WABA1", cc: "92",
                                       phone_number: "3001234567", verified_name: "My Biz" } }.to_json,
         headers: json_headers

    assert_response :unprocessable_entity
    assert_equal "Phone number limit reached for this business.", json_body["message"]
    assert_equal "ADD_NUMBER_FAILED", json_body["errors"]["code"]
  end

  test "a wrong verification code does not connect anything" do
    stub_request(:post, %r{graph.facebook.com/.+/NEWPN/verify_code})
      .to_return(status: 400, headers: { "Content-Type" => "application/json" },
                 body: { error: { message: "Invalid code" } }.to_json)

    assert_no_difference -> { MessagingAccount.count } do
      post "/api/v1/whatsapp_accounts/embedded_signup/phone_numbers/NEWPN/verify.json",
           params:  { embedded_signup: { access_token: "USER_TOKEN", waba_id: "WABA1", code: "123456" } }.to_json,
           headers: json_headers
    end

    assert_response :unprocessable_entity
    assert_equal "CODE_INVALID", json_body["errors"]["code"]
  end

  test "a verified new number is registered and connected" do
    stub_request(:post, %r{graph.facebook.com/.+/NEWPN/verify_code})
      .with(body: { code: "123456" }.to_json)
      .to_return(status: 200, headers: { "Content-Type" => "application/json" }, body: { success: true }.to_json)
    stub_request(:get, "https://graph.facebook.com/oauth/access_token").with(query: hash_including(fb_exchange_token: "USER_TOKEN"))
      .to_return(status: 200, headers: { "Content-Type" => "application/json" },
                 body: { access_token: "LONG_TOKEN", expires_in: 5_183_944 }.to_json)
    stub_request(:get, %r{graph.facebook.com/.+/NEWPN\?})
      .to_return(status: 200, headers: { "Content-Type" => "application/json" },
                 body: { verified_name: "My Biz", display_phone_number: "+92 300 1234567", quality_rating: "GREEN" }.to_json)
    stub_request(:get, %r{graph.facebook.com/.+/WABA1})
      .to_return(status: 200, headers: { "Content-Type" => "application/json" }, body: { id: "WABA1", name: "My WABA" }.to_json)
    register = stub_request(:post, %r{graph.facebook.com/.+/NEWPN/register})
      .to_return(status: 200, headers: { "Content-Type" => "application/json" }, body: { success: true }.to_json)
    stub_request(:post, %r{graph.facebook.com/.+/WABA1/subscribed_apps})
      .to_return(status: 200, headers: { "Content-Type" => "application/json" }, body: { success: true }.to_json)

    assert_difference -> { MessagingAccount.count }, 1 do
      post "/api/v1/whatsapp_accounts/embedded_signup/phone_numbers/NEWPN/verify.json",
           params:  { embedded_signup: { access_token: "USER_TOKEN", waba_id: "WABA1", code: "123-456" } }.to_json,
           headers: json_headers
    end

    assert_response :created
    account = MessagingAccount.find_by!(external_number_id: "NEWPN")
    assert_equal "WABA1", account.external_account_id
    assert_requested register
  end

  private

  def json_headers
    auth_headers_for(users(:owner)).merge("Content-Type" => "application/json")
  end
end
