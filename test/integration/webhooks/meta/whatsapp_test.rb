require "test_helper"

module Webhooks
  module Meta
    class WhatsappTest < ActionDispatch::IntegrationTest
      VERIFY_TOKEN = "test_verify_token"
      APP_SECRET   = "test_app_secret"

      setup do
        ENV["META_VERIFY_TOKEN"] = VERIFY_TOKEN
        ENV["META_APP_SECRET"]   = APP_SECRET
      end

      teardown do
        ENV.delete("META_VERIFY_TOKEN")
        ENV.delete("META_APP_SECRET")
      end

      # ── GET verification ──────────────────────────────────────────────────

      test "GET with correct token returns challenge" do
        get "/api/webhooks/meta/whatsapp",
            params: { "hub.mode" => "subscribe", "hub.verify_token" => VERIFY_TOKEN, "hub.challenge" => "abc123" }
        assert_response :ok
        assert_equal "abc123", response.body
      end

      test "GET with wrong token returns 403" do
        get "/api/webhooks/meta/whatsapp",
            params: { "hub.mode" => "subscribe", "hub.verify_token" => "wrongtoken", "hub.challenge" => "abc123" }
        assert_response :forbidden
      end

      test "GET with wrong mode returns 403" do
        get "/api/webhooks/meta/whatsapp",
            params: { "hub.mode" => "unsubscribe", "hub.verify_token" => VERIFY_TOKEN, "hub.challenge" => "abc123" }
        assert_response :forbidden
      end

      # ── POST valid signature ──────────────────────────────────────────────

      test "POST with valid signature returns 200 fast with one event and one job enqueued" do
        body = fixture_body("inbound_text.json")
        sig  = compute_signature(APP_SECRET, body)

        assert_difference "ProviderWebhookEvent.count", 1 do
          assert_enqueued_with(job: Messaging::ProcessInboundWebhookJob) do
            post "/api/webhooks/meta/whatsapp",
                 params: body,
                 headers: { "Content-Type" => "application/json", "X-Hub-Signature-256" => sig }
          end
        end

        assert_response :ok
        event = ProviderWebhookEvent.order(:created_at).last
        assert_equal "meta_whatsapp", event.provider
        assert_equal "pending", event.status
        assert_equal sig, event.signature
      end

      test "POST creates zero message rows inside the request" do
        body = fixture_body("inbound_text.json")
        sig  = compute_signature(APP_SECRET, body)

        assert_no_difference "Message.count" do
          post "/api/webhooks/meta/whatsapp",
               params: body,
               headers: { "Content-Type" => "application/json", "X-Hub-Signature-256" => sig }
        end
      end

      # ── POST invalid signature ────────────────────────────────────────────

      test "POST with missing signature returns 401 and nothing persisted" do
        body = fixture_body("inbound_text.json")

        assert_no_difference "ProviderWebhookEvent.count" do
          post "/api/webhooks/meta/whatsapp",
               params: body,
               headers: { "Content-Type" => "application/json" }
        end

        assert_response :unauthorized
      end

      test "POST with wrong signature returns 401 and nothing persisted" do
        body = fixture_body("inbound_text.json")

        assert_no_difference "ProviderWebhookEvent.count" do
          post "/api/webhooks/meta/whatsapp",
               params: body,
               headers: { "Content-Type" => "application/json", "X-Hub-Signature-256" => "sha256=wronghex" }
        end

        assert_response :unauthorized
      end

      private

      def fixture_body(filename)
        file_fixture("meta/#{filename}").read
      end

      def compute_signature(secret, body)
        "sha256=" + OpenSSL::HMAC.hexdigest("SHA256", secret, body)
      end
    end
  end
end
