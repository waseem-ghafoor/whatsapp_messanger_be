require "test_helper"

class Messaging::ConnectAccountTest < ActiveSupport::TestCase
  VALID_CREDS = {
    "access_token"        => "xSECRETxTOKENxVALUEx",
    "phone_number_id"     => "NEWPNID",
    "business_account_id" => "WABAID",
    "app_id"              => "APPID"
  }.freeze

  setup do
    ENV["META_GRAPH_API_VERSION"] ||= "v19.0"
    @user = users(:owner)
    @org  = organizations(:owner_org)

    stub_request(:get, /graph.facebook.com.*NEWPNID\?/)
      .to_return(
        status: 200,
        body:   { verified_name: "My Biz", display_phone_number: "+923001234567", quality_rating: "GREEN" }.to_json,
        headers: { "Content-Type" => "application/json" }
      )
    stub_request(:get, /graph.facebook.com.*WABAID/)
      .to_return(
        status: 200,
        body:   { id: "WABAID", name: "My WABA" }.to_json,
        headers: { "Content-Type" => "application/json" }
      )
  end

  test "creates a connected account with display name" do
    result = Messaging::ConnectAccount.call(
      user:         @user,
      organization: @org,
      params:       { name: "New Account", credentials: VALID_CREDS }
    )

    assert result.success?
    account = result.data
    assert_equal "connected", account.status
    assert_equal "My Biz",    account.display_name
  end

  test "names an unnamed account after the number's verified business name" do
    result = Messaging::ConnectAccount.call(
      user:         @user,
      organization: @org,
      params:       { credentials: VALID_CREDS }
    )

    assert result.success?
    assert_equal "My Biz", result.data.name
  end

  test "keeps a name the user chose" do
    result = Messaging::ConnectAccount.call(
      user:         @user,
      organization: @org,
      params:       { name: "Sales line", credentials: VALID_CREDS }
    )

    assert result.success?
    assert_equal "Sales line", result.data.name
  end

  test "returns failure for missing credentials" do
    result = Messaging::ConnectAccount.call(
      user:         @user,
      organization: @org,
      params:       { name: "X", credentials: { "access_token" => "only_this" } }
    )

    assert result.failure?
    assert_equal "VALIDATION_FAILED", result.code
  end

  test "returns friendly error when phone_number_id already claimed" do
    # owner_account already has external_number_id = "111111111111111"
    duplicate_creds = VALID_CREDS.merge("phone_number_id" => "111111111111111")

    stub_request(:get, /graph.facebook.com.*111111111111111\?/).to_return(
      status: 200,
      body:   { verified_name: "X", display_phone_number: "+0", quality_rating: "GREEN" }.to_json,
      headers: { "Content-Type" => "application/json" }
    )

    result = Messaging::ConnectAccount.call(
      user:         users(:intruder),
      organization: organizations(:intruder_org),
      params:       { name: "Dup", credentials: duplicate_creds }
    )

    assert result.failure?
    assert_equal "PHONE_NUMBER_TAKEN", result.code
  end

  test "account stays in error when Meta returns 401" do
    stub_request(:get, /graph.facebook.com.*NEWPNID\?/).to_return(
      status: 401,
      body:   { error: { message: "Bad token", code: 190, fbtrace_id: "x" } }.to_json,
      headers: { "Content-Type" => "application/json" }
    )

    result = Messaging::ConnectAccount.call(
      user:         @user,
      organization: @org,
      params:       { name: "Bad", credentials: VALID_CREDS }
    )

    assert result.failure?
    # Credential value must not appear in the error message
    refute result.message.include?("xSECRETxTOKENxVALUEx")
  end
end
