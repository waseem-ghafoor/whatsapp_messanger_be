require "test_helper"

module Api
  class TokenAuthenticatorTest < ActiveSupport::TestCase
    test "valid token authenticates successfully" do
      result = TokenAuthenticator.call("Bearer #{OWNER_RAW_TOKEN}")
      assert result.ok
      assert_equal api_tokens(:owner_token).id, result.token.id
    end

    test "unknown token returns INVALID_TOKEN" do
      result = TokenAuthenticator.call("Bearer pi_wa_test_unknowntoken")
      assert_not result.ok
      assert_equal :INVALID_TOKEN, result.code
    end

    test "missing header returns INVALID_TOKEN" do
      result = TokenAuthenticator.call(nil)
      assert_not result.ok
      assert_equal :INVALID_TOKEN, result.code
    end

    test "malformed header without Bearer prefix returns INVALID_TOKEN" do
      result = TokenAuthenticator.call("Token foo")
      assert_not result.ok
      assert_equal :INVALID_TOKEN, result.code
    end

    test "revoked token returns TOKEN_REVOKED" do
      result = TokenAuthenticator.call("Bearer #{REVOKED_RAW_TOKEN}")
      assert_not result.ok
      assert_equal :TOKEN_REVOKED, result.code
    end

    test "expired token returns TOKEN_REVOKED" do
      result = TokenAuthenticator.call("Bearer #{EXPIRED_RAW_TOKEN}")
      assert_not result.ok
      assert_equal :TOKEN_REVOKED, result.code
    end

    test "suspended application token returns TOKEN_REVOKED" do
      result = TokenAuthenticator.call("Bearer #{SUSPENDED_APP_RAW_TOKEN}")
      assert_not result.ok
      assert_equal :TOKEN_REVOKED, result.code
    end

    test "authentication touches last_used_at" do
      token = api_tokens(:owner_token)
      token.update_column(:last_used_at, 2.minutes.ago)

      TokenAuthenticator.call("Bearer #{OWNER_RAW_TOKEN}")

      assert token.reload.last_used_at > 1.minute.ago
    end
  end
end
