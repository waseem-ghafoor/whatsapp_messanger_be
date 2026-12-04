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
end
