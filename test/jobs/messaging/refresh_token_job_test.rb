require "test_helper"

class Messaging::RefreshTokenJobTest < ActiveSupport::TestCase
  setup do
    ENV["META_GRAPH_API_VERSION"] ||= "v19.0"
    ENV["META_APP_ID"]            ||= "TEST_APP_ID"
    ENV["META_APP_SECRET"]        ||= "TEST_APP_SECRET"

    @account = messaging_accounts(:owner_account)
    # Give it valid-looking credentials so the job proceeds
    @account.update!(
      credentials: {
        access_token: "OLD_TOKEN", phone_number_id: "111111111111111",
        business_account_id: "222222222222222", app_id: "333333333333333"
      }.to_json
    )
  end

  test "updates credentials and token_expires_at on successful refresh" do
    stub_request(:get, /graph.facebook.com\/oauth\/access_token.*fb_exchange_token/)
      .to_return(
        status:  200,
        body:    { access_token: "NEW_TOKEN", expires_in: 5_183_944 }.to_json,
        headers: { "Content-Type" => "application/json" }
      )

    Messaging::RefreshTokenJob.perform_now(@account.id)
    @account.reload

    creds = Messaging::Providers::MetaWhatsapp::Credentials.from_json(@account.credentials)
    assert_equal "NEW_TOKEN", creds.access_token
    assert @account.token_expires_at.present?
  end

  test "sets status error on refresh failure" do
    stub_request(:get, /graph.facebook.com\/oauth\/access_token.*fb_exchange_token/)
      .to_return(
        status:  400,
        body:    { error: { message: "Token expired", code: 190 } }.to_json,
        headers: { "Content-Type" => "application/json" }
      )

    Messaging::RefreshTokenJob.perform_now(@account.id)
    @account.reload

    assert_equal "error", @account.status
  end

  test "skips missing account gracefully" do
    assert_nothing_raised { Messaging::RefreshTokenJob.perform_now("00000000-0000-0000-0000-999999999999") }
  end
end
