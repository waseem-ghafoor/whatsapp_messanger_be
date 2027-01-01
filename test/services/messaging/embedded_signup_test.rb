require "test_helper"

class Messaging::EmbeddedSignupTest < ActiveSupport::TestCase
  FAKE_CODE        = "FAKE_AUTH_CODE".freeze
  FAKE_WABA_ID     = "NEWWABAID".freeze
  FAKE_PN_ID       = "NEWPNID2".freeze
  FAKE_TOKEN       = "xLONGxLIVEDxTOKENx".freeze

  setup do
    ENV["META_GRAPH_API_VERSION"] ||= "v19.0"
    ENV["META_APP_ID"]            ||= "TEST_APP_ID"
    ENV["META_APP_SECRET"]        ||= "TEST_APP_SECRET"

    @user = users(:owner)
    @org  = organizations(:owner_org)

    # Token exchange endpoint
    stub_request(:get, /graph.facebook.com\/oauth\/access_token.*FAKE_AUTH_CODE/)
      .to_return(
        status:  200,
        body:    { access_token: FAKE_TOKEN, expires_in: 5_183_944 }.to_json,
        headers: { "Content-Type" => "application/json" }
      )

    # Phone number metadata
    stub_request(:get, /graph.facebook.com.*#{FAKE_PN_ID}\?/)
      .to_return(
        status:  200,
        body:    { verified_name: "Signup Biz", display_phone_number: "+923009876543", quality_rating: "GREEN" }.to_json,
        headers: { "Content-Type" => "application/json" }
      )

    # WABA metadata
    stub_request(:get, /graph.facebook.com.*#{FAKE_WABA_ID}/)
      .to_return(
        status:  200,
        body:    { id: FAKE_WABA_ID, name: "Signup WABA" }.to_json,
        headers: { "Content-Type" => "application/json" }
      )

    # Phone number registration (best-effort, non-blocking)
    stub_request(:post, /graph.facebook.com.*#{FAKE_PN_ID}\/register/)
      .to_return(status: 200, body: { success: true }.to_json,
                 headers: { "Content-Type" => "application/json" })

    # WABA subscription (best-effort, non-blocking)
    stub_request(:post, /graph.facebook.com.*#{FAKE_WABA_ID}\/subscribed_apps/)
      .to_return(status: 200, body: { success: true }.to_json,
                 headers: { "Content-Type" => "application/json" })
  end

  test "creates a connected account from embedded signup code" do
    result = Messaging::EmbeddedSignup.call(
      user:            @user,
      organization:    @org,
      code:            FAKE_CODE,
      waba_id:         FAKE_WABA_ID,
      phone_number_id: FAKE_PN_ID,
      name:            "Meta Signup Account"
    )

    assert result.success?, "Expected success but got: #{result.message}"
    account = result.data
    assert_equal "connected",    account.status
    assert_equal "Signup Biz",   account.display_name
    assert account.token_expires_at.present?, "Expected token_expires_at to be set"
  end

  test "creates an account from the popup's user access token" do
    stub_request(:get, "https://graph.facebook.com/oauth/access_token")
      .with(query: hash_including(grant_type: "fb_exchange_token", fb_exchange_token: "SHORT_USER_TOKEN"))
      .to_return(status: 200, body: { access_token: FAKE_TOKEN, expires_in: 5_183_944 }.to_json,
                 headers: { "Content-Type" => "application/json" })

    result = Messaging::EmbeddedSignup.call(
      user: @user, organization: @org, access_token: "SHORT_USER_TOKEN",
      waba_id: FAKE_WABA_ID, phone_number_id: FAKE_PN_ID
    )

    assert result.success?, "Expected success but got: #{result.message}"
    assert_equal "connected", result.data.status
  end

  test "code exchange retries with the frontend redirect_uri on a mismatch" do
    original = ENV.fetch("FRONTEND_DOMAIN", nil)
    ENV["FRONTEND_DOMAIN"] = "http://localhost:5173/"
    mismatch = { error: { message: "Error validating verification code", code: 100, error_subcode: 36_008 } }.to_json
    stub_request(:get, /graph.facebook.com\/oauth\/access_token.*FAKE_AUTH_CODE/)
      .to_return(status: 400, body: mismatch, headers: { "Content-Type" => "application/json" })
    with_uri = stub_request(:get, "https://graph.facebook.com/oauth/access_token")
      .with(query: hash_including(code: FAKE_CODE, redirect_uri: "http://localhost:5173/"))
      .to_return(status: 200, body: { access_token: FAKE_TOKEN, expires_in: 5_183_944 }.to_json,
                 headers: { "Content-Type" => "application/json" })

    result = Messaging::EmbeddedSignup.call(
      user: @user, organization: @org, code: FAKE_CODE,
      waba_id: FAKE_WABA_ID, phone_number_id: FAKE_PN_ID
    )

    assert result.success?, "Expected success but got: #{result.message}"
    assert_requested with_uri
  ensure
    ENV["FRONTEND_DOMAIN"] = original
  end

  test "returns failure when token exchange fails" do
    stub_request(:get, /graph.facebook.com\/oauth\/access_token.*FAKE_AUTH_CODE/)
      .to_return(
        status:  400,
        body:    { error: { message: "Invalid code", code: 100 } }.to_json,
        headers: { "Content-Type" => "application/json" }
      )

    result = Messaging::EmbeddedSignup.call(
      user:            @user,
      organization:    @org,
      code:            FAKE_CODE,
      waba_id:         FAKE_WABA_ID,
      phone_number_id: FAKE_PN_ID
    )

    assert result.failure?
    assert_equal "TOKEN_EXCHANGE_FAILED", result.code
  end

  test "phone registration failure does not prevent account creation" do
    stub_request(:post, /graph.facebook.com.*#{FAKE_PN_ID}\/register/)
      .to_return(status: 500, body: { error: { message: "Server error" } }.to_json,
                 headers: { "Content-Type" => "application/json" })

    result = Messaging::EmbeddedSignup.call(
      user:            @user,
      organization:    @org,
      code:            FAKE_CODE,
      waba_id:         FAKE_WABA_ID,
      phone_number_id: FAKE_PN_ID
    )

    assert result.success?, "Registration failure should not block account creation"
  end

  test "discovers waba and phone number ids when the browser could not supply them" do
    stub_request(:get, /graph.facebook.com.*debug_token/)
      .to_return(status: 200, headers: { "Content-Type" => "application/json" }, body: {
        data: { granular_scopes: [ { scope: "whatsapp_business_management", target_ids: [ FAKE_WABA_ID ] } ] }
      }.to_json)
    stub_request(:get, /graph.facebook.com.*#{FAKE_WABA_ID}\/phone_numbers/)
      .to_return(status: 200, headers: { "Content-Type" => "application/json" },
                 body: { data: [ { id: FAKE_PN_ID } ] }.to_json)

    result = Messaging::EmbeddedSignup.call(
      user: @user, organization: @org, code: FAKE_CODE, waba_id: "", phone_number_id: ""
    )

    assert result.success?, "Expected success but got: #{result.message}"
    assert_equal FAKE_PN_ID,   result.data.external_number_id
    assert_equal FAKE_WABA_ID, result.data.external_account_id
  end

  test "asks the customer to choose when the token has several numbers" do
    stub_request(:get, /graph.facebook.com.*debug_token/)
      .to_return(status: 200, headers: { "Content-Type" => "application/json" }, body: {
        data: { granular_scopes: [
          { scope: "whatsapp_business_management", target_ids: [ "TESTWABA", FAKE_WABA_ID ] },
          { scope: "whatsapp_business_messaging",  target_ids: [ FAKE_WABA_ID ] }
        ] }
      }.to_json)
    stub_request(:get, /graph.facebook.com.*TESTWABA\?/)
      .to_return(status: 200, headers: { "Content-Type" => "application/json" },
                 body: { id: "TESTWABA", name: "Test WhatsApp Business Account" }.to_json)
    stub_request(:get, /graph.facebook.com.*TESTWABA\/phone_numbers/)
      .to_return(status: 200, headers: { "Content-Type" => "application/json" },
                 body: { data: [ { id: "TESTPN", display_phone_number: "+1 555-171-7557", verified_name: "Test Number" } ] }.to_json)
    stub_request(:get, /graph.facebook.com.*#{FAKE_WABA_ID}\/phone_numbers/)
      .to_return(status: 200, headers: { "Content-Type" => "application/json" },
                 body: { data: [ { id: FAKE_PN_ID, display_phone_number: "+92 300 9876543", verified_name: "Signup Biz" } ] }.to_json)

    assert_no_difference -> { MessagingAccount.count } do
      result = Messaging::EmbeddedSignup.call(
        user: @user, organization: @org, code: FAKE_CODE, waba_id: "", phone_number_id: ""
      )

      assert result.failure?
      assert_equal "CHOOSE_NUMBER", result.code
      candidates = result.details[:candidates]
      assert_equal [ "TESTPN", FAKE_PN_ID ], candidates.map { |c| c[:phone_number_id] }
      assert candidates.first[:test_number], "Meta's +1 555 Test Number should be flagged"
      refute candidates.last[:test_number]
      assert_equal "Signup WABA", candidates.last[:waba_name]
    end
  end

  test "uses the only number on the WABA the popup reported" do
    stub_request(:get, /graph.facebook.com.*debug_token/)
      .to_return(status: 200, headers: { "Content-Type" => "application/json" }, body: {
        data: { granular_scopes: [ { scope: "whatsapp_business_management", target_ids: [ "OTHERWABA", FAKE_WABA_ID ] } ] }
      }.to_json)
    stub_request(:get, /graph.facebook.com.*OTHERWABA/)
      .to_return(status: 200, headers: { "Content-Type" => "application/json" },
                 body: { data: [ { id: "OTHERPN" } ] }.to_json)
    stub_request(:get, /graph.facebook.com.*#{FAKE_WABA_ID}\/phone_numbers/)
      .to_return(status: 200, headers: { "Content-Type" => "application/json" },
                 body: { data: [ { id: FAKE_PN_ID } ] }.to_json)

    result = Messaging::EmbeddedSignup.call(
      user: @user, organization: @org, code: FAKE_CODE, waba_id: FAKE_WABA_ID, phone_number_id: ""
    )

    assert result.success?, "Expected success but got: #{result.message}"
    assert_equal FAKE_PN_ID, result.data.external_number_id
  end

  test "fails clearly when no phone number can be found" do
    stub_request(:get, /graph.facebook.com.*debug_token/)
      .to_return(status: 200, headers: { "Content-Type" => "application/json" },
                 body: { data: { granular_scopes: [] } }.to_json)

    result = Messaging::EmbeddedSignup.call(
      user: @user, organization: @org, code: FAKE_CODE, waba_id: "", phone_number_id: ""
    )

    assert result.failure?
    assert_equal "SIGNUP_INCOMPLETE", result.code
  end

  test "reconnecting the same number refreshes the token instead of failing" do
    first = Messaging::EmbeddedSignup.call(
      user: @user, organization: @org, code: FAKE_CODE, waba_id: FAKE_WABA_ID, phone_number_id: FAKE_PN_ID
    ).data
    first.update!(status: :error)

    assert_no_difference -> { MessagingAccount.count } do
      result = Messaging::EmbeddedSignup.call(
        user: @user, organization: @org, code: FAKE_CODE, waba_id: FAKE_WABA_ID, phone_number_id: FAKE_PN_ID
      )
      assert result.success?, result.message
      assert_equal first.id, result.data.id
      assert_equal "connected", result.data.status
    end
  end

  test "will not take over a number connected by another organization" do
    Messaging::EmbeddedSignup.call(
      user: users(:intruder), organization: organizations(:intruder_org),
      code: FAKE_CODE, waba_id: FAKE_WABA_ID, phone_number_id: FAKE_PN_ID
    )

    result = Messaging::EmbeddedSignup.call(
      user: @user, organization: @org, code: FAKE_CODE, waba_id: FAKE_WABA_ID, phone_number_id: FAKE_PN_ID
    )
    assert result.failure?
    assert_equal "PHONE_NUMBER_TAKEN", result.code
  end

  test "a number shared with the phone app is not registered again and its history is requested" do
    stub_number(platform_type: "CLOUD_API", status: "CONNECTED", is_on_biz_app: true)
    sync = stub_request(:post, /graph.facebook.com.*#{FAKE_PN_ID}\/smb_app_data/)
      .to_return(status: 200, body: { success: true }.to_json, headers: { "Content-Type" => "application/json" })

    result = signup

    assert result.success?, result.message
    assert_equal "connected", result.data.status
    assert_requested sync, times: 2
    assert_not_requested :post, /#{FAKE_PN_ID}\/register/
  end

  test "a number still only on the phone app is reported, not shown as connected" do
    stub_number(platform_type: "ON_PREMISE", status: "DISCONNECTED", is_on_biz_app: true)

    result = signup

    assert_not_requested :post, /#{FAKE_PN_ID}\/register/

    assert result.failure?
    assert_equal "NUMBER_NOT_ACTIVE", result.code
    account = MessagingAccount.find_by!(external_number_id: FAKE_PN_ID)
    assert account.error?
    assert_match "phone app", account.last_error
  end

  test "a refused webhook subscription is kept on the account" do
    stub_request(:post, /graph.facebook.com.*#{FAKE_WABA_ID}\/subscribed_apps/)
      .to_return(status: 400, body: { error: { message: "No permission" } }.to_json, headers: { "Content-Type" => "application/json" })

    account = signup.data
    assert account.failing?
    assert_match "No permission", account.last_error
  end

  private

  def signup
    Messaging::EmbeddedSignup.call(
      user: @user, organization: @org, code: FAKE_CODE, waba_id: FAKE_WABA_ID, phone_number_id: FAKE_PN_ID
    )
  end

  def stub_number(**state)
    stub_request(:get, /graph.facebook.com.*#{FAKE_PN_ID}\?/)
      .to_return(status: 200, headers: { "Content-Type" => "application/json" },
                 body: { verified_name: "Signup Biz", display_phone_number: "+923009876543", quality_rating: "GREEN", **state }.to_json)
  end
end
