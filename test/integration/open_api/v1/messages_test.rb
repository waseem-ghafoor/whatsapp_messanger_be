require "test_helper"

module OpenApi
  module V1
    class MessagesTest < ActionDispatch::IntegrationTest
      setup do
        @account = messaging_accounts(:owner_account)
        stub_meta_send_success
      end

      # ── Authentication ────────────────────────────────────────────────────

      test "unauthenticated request returns 401" do
        post "/open_api/v1/messages", params: valid_params, as: :json
        assert_response :unauthorized
        assert_equal "INVALID_TOKEN", json_body.dig("error", "code")
      end

      test "revoked token returns 401" do
        post "/open_api/v1/messages",
             params: valid_params,
             headers: api_token_headers(REVOKED_RAW_TOKEN),
             as: :json
        assert_response :unauthorized
      end

      # ── Scope ────────────────────────────────────────────────────────────

      test "token without messages:write returns 403" do
        post "/open_api/v1/messages",
             params: valid_params,
             headers: api_token_headers(READONLY_RAW_TOKEN),
             as: :json
        assert_response :forbidden
        assert_equal "INSUFFICIENT_SCOPE", json_body.dig("error", "code")
      end

      # ── Sending ──────────────────────────────────────────────────────────

      test "POST creates a pending message and enqueues job" do
        assert_enqueued_with(job: Messaging::SendMessageJob) do
          post "/open_api/v1/messages",
               params: valid_params,
               headers: api_token_headers(OWNER_RAW_TOKEN),
               as: :json
        end

        assert_response :created
        data = json_body["data"]
        assert_equal "pending", data["status"]
        assert_equal "outbound", data["direction"]
      end

      test "another owner's whatsapp_account_id returns WHATSAPP_ACCOUNT_NOT_FOUND" do
        params = valid_params.merge(whatsapp_account_id: messaging_accounts(:intruder_account).id)
        post "/open_api/v1/messages",
             params: params,
             headers: api_token_headers(OWNER_RAW_TOKEN),
             as: :json

        assert_response :not_found
        assert_equal "WHATSAPP_ACCOUNT_NOT_FOUND", json_body.dig("error", "code")
      end

      test "repeating POST with same client_reference returns original and sends once" do
        ref = "idempotency-key-001"

        2.times do
          post "/open_api/v1/messages",
               params: valid_params.merge(client_reference: ref),
               headers: api_token_headers(OWNER_RAW_TOKEN),
               as: :json
        end

        assert_equal 1, Message.where("payload @> ?", { client_reference: ref }.to_json).count
      end

      # ── Reading ──────────────────────────────────────────────────────────

      test "GET own message returns it" do
        message = messages(:owner_message)
        get "/open_api/v1/messages/#{message.id}",
            headers: api_token_headers(OWNER_RAW_TOKEN)
        assert_response :ok
        assert_equal message.id, json_body.dig("data", "id")
      end

      test "intruder cannot read owner's message" do
        get "/open_api/v1/messages/#{messages(:owner_message).id}",
            headers: api_token_headers(INTRUDER_RAW_TOKEN)
        assert_response :not_found
      end

      private

      def valid_params
        {
          whatsapp_account_id: @account.id,
          to:                  "+923009999999",
          type:                "text",
          text:                { body: "Hello from Open API" }
        }
      end

      def stub_meta_send_success
        stub_request(:post, /graph\.facebook\.com/)
          .to_return(
            status:  200,
            body:    { messages: [ { id: "wamid.newmsg001" } ] }.to_json,
            headers: { "Content-Type" => "application/json" }
          )
      end
    end
  end
end
