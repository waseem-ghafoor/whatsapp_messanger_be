require "test_helper"

module OpenApi
  module V1
    class WhatsappAccountsTest < ActionDispatch::IntegrationTest
      test "returns owner's accounts" do
        get "/open_api/v1/whatsapp_accounts",
            headers: api_token_headers(OWNER_RAW_TOKEN)
        assert_response :ok
        ids = json_body["data"].map { |a| a["id"] }
        assert_includes ids, messaging_accounts(:owner_account).id
        assert_not_includes ids, messaging_accounts(:intruder_account).id
      end

      test "unauthenticated returns 401" do
        get "/open_api/v1/whatsapp_accounts"
        assert_response :unauthorized
      end
    end
  end
end
