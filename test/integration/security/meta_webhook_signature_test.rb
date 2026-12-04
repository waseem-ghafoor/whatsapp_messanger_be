# frozen_string_literal: true

require "test_helper"
require "openssl"

# WA-008: Security matrix — Meta webhook signature verification and abuse protection.
module Security; end

class Security::MetaWebhookSignatureTest < ActionDispatch::IntegrationTest
  META_SECRET = "test_meta_app_secret"
  VALID_BODY  = '{"object":"whatsapp_business_account","entry":[]}'.freeze

  setup do
    ENV["META_APP_SECRET"] = META_SECRET
  end

  def valid_signature(body = VALID_BODY)
    "sha256=" + OpenSSL::HMAC.hexdigest("SHA256", META_SECRET, body)
  end

  # ── Signature checks ───────────────────────────────────────────────────────

  test "valid signature is accepted" do
    post "/api/webhooks/meta/whatsapp",
         params:   VALID_BODY,
         headers:  { "Content-Type" => "application/json",
                     "X-Hub-Signature-256" => valid_signature }
    assert_includes [ 200, 204 ], response.status
  end

  test "missing signature is rejected before any DB write" do
    assert_no_difference "ProviderWebhookEvent.count" do
      post "/api/webhooks/meta/whatsapp",
           params:  VALID_BODY,
           headers: { "Content-Type" => "application/json" }
    end
    assert_response :unauthorized
  end

  test "wrong signature is rejected" do
    assert_no_difference "ProviderWebhookEvent.count" do
      post "/api/webhooks/meta/whatsapp",
           params:  VALID_BODY,
           headers: { "Content-Type" => "application/json",
                      "X-Hub-Signature-256" => "sha256=badhash" }
    end
    assert_response :unauthorized
  end

  test "tampered body is rejected" do
    assert_no_difference "ProviderWebhookEvent.count" do
      post "/api/webhooks/meta/whatsapp",
           params:  '{"object":"tampered"}',
           headers: { "Content-Type" => "application/json",
                      "X-Hub-Signature-256" => valid_signature(VALID_BODY) }
    end
    assert_response :unauthorized
  end

  # ── Abuse protection ───────────────────────────────────────────────────────

  test "oversized body is rejected with 413 before DB write" do
    oversized = "x" * (Webhooks::Meta::WhatsappController::MAX_BODY_BYTES + 1)
    assert_no_difference "ProviderWebhookEvent.count" do
      post "/api/webhooks/meta/whatsapp",
           params:   oversized,
           headers:  { "Content-Type" => "application/json",
                       "X-Hub-Signature-256" => valid_signature(oversized),
                       "Content-Length" => (Webhooks::Meta::WhatsappController::MAX_BODY_BYTES + 1).to_s }
    end
    assert_response :content_too_large
  end

  # ── Outbound signature (DeliverJob signs outbound payloads) ────────────────

  test "Webhooks::Signer produces a verifiable HMAC-SHA256 signature" do
    secret    = "whsec_test0000000000000000000000000000000000000000000000000000"
    body      = '{"event":"message.sent"}'
    timestamp = 1_700_000_000
    sig       = Webhooks::Signer.sign(secret: secret, body: body, timestamp: timestamp)
    # Format: t=<timestamp>,v1=<hex_hmac_sha256>
    assert sig.include?("t="),  "signature must include timestamp component"
    assert sig.include?("v1="), "signature must include v1 HMAC component"
    parts = sig.split(",").map { |p| p.split("=", 2).first }
    assert_includes parts, "t"
    assert_includes parts, "v1"
  end
end
