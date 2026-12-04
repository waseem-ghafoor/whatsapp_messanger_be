require "test_helper"

module Webhooks
  module ThreeSixtyDialog
    class WhatsappTest < ActionDispatch::IntegrationTest
      WEBHOOK_SECRET = "test_360_webhook_secret"

      setup do
        ENV["THREE_SIXTY_DIALOG_WEBHOOK_SECRET"] = WEBHOOK_SECRET
      end

      teardown do
        ENV.delete("THREE_SIXTY_DIALOG_WEBHOOK_SECRET")
      end

      # ── POST valid signature ──────────────────────────────────────────────

      test "POST with valid signature returns 200 and one event enqueued" do
        body = fixture_body("inbound_text.json")
        sig  = compute_signature(WEBHOOK_SECRET, body)

        assert_difference "ProviderWebhookEvent.count", 1 do
          assert_enqueued_with(job: Messaging::ProcessInboundWebhookJob) do
            post "/api/webhooks/three_sixty_dialog/whatsapp",
                 params:  body,
                 headers: { "Content-Type" => "application/json", "X-360Dialog-Signature" => sig }
          end
        end

        assert_response :ok
        event = ProviderWebhookEvent.order(:created_at).last
        assert_equal "three_sixty_dialog", event.provider
        assert_equal "pending", event.status
        assert_equal sig, event.signature
      end

      test "POST creates zero message rows inside the request" do
        body = fixture_body("inbound_text.json")
        sig  = compute_signature(WEBHOOK_SECRET, body)

        assert_no_difference "Message.count" do
          post "/api/webhooks/three_sixty_dialog/whatsapp",
               params:  body,
               headers: { "Content-Type" => "application/json", "X-360Dialog-Signature" => sig }
        end
      end

      # ── POST invalid signature ────────────────────────────────────────────

      test "POST with missing signature returns 401 and nothing persisted" do
        body = fixture_body("inbound_text.json")

        assert_no_difference "ProviderWebhookEvent.count" do
          post "/api/webhooks/three_sixty_dialog/whatsapp",
               params:  body,
               headers: { "Content-Type" => "application/json" }
        end

        assert_response :unauthorized
      end

      test "POST with wrong signature returns 401 and nothing persisted" do
        body = fixture_body("inbound_text.json")

        assert_no_difference "ProviderWebhookEvent.count" do
          post "/api/webhooks/three_sixty_dialog/whatsapp",
               params:  body,
               headers: { "Content-Type" => "application/json", "X-360Dialog-Signature" => "sha256=wronghex" }
        end

        assert_response :unauthorized
      end

      private

      def fixture_body(filename)
        file_fixture("three_sixty_dialog/#{filename}").read
      end

      def compute_signature(secret, body)
        "sha256=" + OpenSSL::HMAC.hexdigest("SHA256", secret, body)
      end
    end
  end
end
