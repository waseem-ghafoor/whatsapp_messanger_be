require "test_helper"

module OpenApi
  module V1
    class WebhooksTest < ActionDispatch::IntegrationTest
      test "POST /webhooks creates a webhook and returns secret once" do
        post "/open_api/v1/webhooks",
             params: { url: "https://example.com/hook", events: %w[message.received] },
             headers: api_token_headers(OWNER_RAW_TOKEN),
             as: :json
        assert_response :created
        data = json_body["data"]
        assert data.key?("secret")
        assert data["secret"].start_with?("whsec_")
        assert_equal "https://example.com/hook", data["url"]
      end

      test "POST /webhooks with http:// non-localhost URL is rejected" do
        post "/open_api/v1/webhooks",
             params: { url: "http://example.com/hook", events: %w[message.received] },
             headers: api_token_headers(OWNER_RAW_TOKEN),
             as: :json
        assert_response :unprocessable_entity
      end

      test "GET /webhooks returns application's own hooks" do
        get "/open_api/v1/webhooks", headers: api_token_headers(OWNER_RAW_TOKEN)
        assert_response :ok
        ids = json_body["data"].map { |h| h["id"] }
        assert_includes ids, api_webhooks(:owner_webhook).id
        assert_not_includes ids, api_webhooks(:intruder_webhook).id
      end

      test "GET /webhooks/:id does not expose secret" do
        get "/open_api/v1/webhooks/#{api_webhooks(:owner_webhook).id}",
            headers: api_token_headers(OWNER_RAW_TOKEN)
        assert_response :ok
        assert_not json_body["data"].key?("secret")
      end

      test "PATCH /webhooks/:id updates the hook" do
        patch "/open_api/v1/webhooks/#{api_webhooks(:owner_webhook).id}",
              params: { description: "Updated" },
              headers: api_token_headers(OWNER_RAW_TOKEN),
              as: :json
        assert_response :ok
        assert_equal "Updated", json_body.dig("data", "description")
      end

      test "DELETE /webhooks/:id deletes it" do
        delete "/open_api/v1/webhooks/#{api_webhooks(:owner_webhook).id}",
               headers: api_token_headers(OWNER_RAW_TOKEN)
        assert_response :ok
        assert_not ApiWebhook.exists?(api_webhooks(:owner_webhook).id)
      end

      test "intruder cannot access owner's webhook" do
        get "/open_api/v1/webhooks/#{api_webhooks(:owner_webhook).id}",
            headers: api_token_headers(INTRUDER_RAW_TOKEN)
        assert_response :not_found
      end

      test "webhook subscribed only to message.received does not receive message.delivered delivery" do
        # Intruder webhook only subscribes to message.received
        wh = api_webhooks(:intruder_webhook)
        assert_not wh.subscribed_to?("message.delivered")
      end
    end
  end
end
