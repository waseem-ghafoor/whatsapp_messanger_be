require "test_helper"

class ApiTokenTest < ActiveSupport::TestCase
  test "generate returns a token and raw value" do
    token, raw = ApiToken.generate
    assert_not_nil raw
    assert raw.start_with?("pi_wa_")
    assert_equal Digest::SHA256.hexdigest(raw), token.token_digest
    assert_equal raw.first(12), token.token_prefix
    assert_equal ApiToken::DEFAULT_SCOPES, token.scopes
  end

  test "authenticate finds token by digest" do
    token, raw = ApiToken.generate
    token.api_application = api_applications(:owner_app)
    token.save!
    found = ApiToken.authenticate(raw)
    assert_equal token.id, found.id
  end

  test "active? is false when revoked" do
    token = api_tokens(:revoked_token)
    assert_not token.active?
  end

  test "active? is false when expired" do
    token = api_tokens(:expired_token)
    assert_not token.active?
  end

  test "active? is true for a valid token" do
    token = api_tokens(:owner_token)
    assert token.active?
  end

  test "allows? returns true for a granted scope" do
    assert api_tokens(:owner_token).allows?("messages:write")
  end

  test "allows? returns false for a missing scope" do
    assert_not api_tokens(:readonly_token).allows?("messages:write")
  end

  test "revoke! sets revoked_at" do
    token = api_tokens(:owner_token)
    token.revoke!
    assert_not_nil token.revoked_at
    assert_not token.active?
  end

  test "raw token is never stored in token_digest field" do
    token, raw = ApiToken.generate
    token.api_application = api_applications(:owner_app)
    token.save!
    assert_not_equal raw, token.reload.token_digest
  end
end
