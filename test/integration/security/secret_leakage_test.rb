# frozen_string_literal: true

require "test_helper"

# WA-008: Security matrix — secret leakage.
#
# Verifies that Meta credentials, token digests, and webhook secrets never
# appear in any API response body.
module Security; end

class Security::SecretLeakageTest < ActionDispatch::IntegrationTest
  setup do
    @owner_headers    = api_token_headers(AuthHelpers::OWNER_RAW_TOKEN)
    @owner_user_hdrs  = auth_headers_for(users(:owner))
    @account          = messaging_accounts(:owner_account)
    @app              = api_applications(:owner_app)
    @webhook          = api_webhooks(:owner_webhook)
  end

  test "account show does not leak credentials" do
    get "/api/v1/whatsapp_accounts/#{@account.id}", headers: @owner_user_hdrs
    assert_response :ok
    body = response.body
    refute body.include?("credentials"),      "credentials must not appear in response"
    refute body.include?("access_token"),     "access_token must not appear in response"
    refute body.include?("encryptedblob"),    "encrypted blob must not appear in response"
  end

  test "api application show does not leak token digests" do
    get "/api/v1/api_applications/#{@app.id}", headers: @owner_user_hdrs
    assert_response :ok
    body = response.body
    refute body.include?("token_digest"), "token_digest must not appear in response"
  end

  test "api webhook show does not leak webhook secret" do
    get "/api/v1/api_webhooks/#{@webhook.id}", headers: @owner_user_hdrs
    assert_response :ok
    body = response.body
    refute body.include?(@webhook.secret), "webhook secret must not appear in response"
    # The secret field itself must be absent or redacted
    parsed = JSON.parse(body)
    webhook_data = parsed.dig("data") || {}
    refute webhook_data.key?("secret"), "secret key must not be present in response data"
  end

  test "open-api message show does not expose body from other owner" do
    # intruder trying to get owner message gets 404, not the owner's message body
    intruder_headers = api_token_headers(AuthHelpers::INTRUDER_RAW_TOKEN)
    owner_msg = messages(:owner_message)
    get "/open_api/v1/messages/#{owner_msg.id}", headers: intruder_headers
    assert_response :not_found
    refute response.body.include?(owner_msg.body.to_s), "owner message body must not leak to intruder"
  end

  private

  def json_body
    JSON.parse(response.body)
  rescue JSON::ParserError
    {}
  end
end
