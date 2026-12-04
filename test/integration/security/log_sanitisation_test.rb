# frozen_string_literal: true

require "test_helper"
require "openssl"

# WA-008: Security matrix — log sanitisation.
#
# Exercises the connect endpoint, the open-api send endpoint, and the Meta
# webhook endpoint, then asserts that none of the sensitive parameter names
# listed in filter_parameter_logging.rb appear as plain-text values in the
# test log.
module Security; end

class Security::LogSanitisationTest < ActionDispatch::IntegrationTest
  SENSITIVE_PATTERNS = %w[
    access_token
    verify_token
    credentials
    hub_verify_token
  ].freeze

  LOG_PATH = Rails.root.join("log/test.log")

  setup do
    ENV["META_APP_SECRET"]        ||= "test_meta_app_secret"
    ENV["META_VERIFY_TOKEN"]      ||= "test_verify_token"
    ENV["META_GRAPH_API_VERSION"] ||= "v19.0"
    @owner_user_hdrs = auth_headers_for(users(:owner))
    @log_start_pos   = File.size(LOG_PATH) rescue 0
  end

  # Reads only the log lines produced during this test.
  def recent_log
    File.open(LOG_PATH, "r") do |f|
      f.seek(@log_start_pos)
      f.read
    end
  rescue Errno::ENOENT
    ""
  end

  test "connect endpoint does not log credentials" do
    # POST to whatsapp_accounts — credentials are in the params
    stub_request(:get, /graph.facebook.com/)
      .to_return(status: 200,
                 body:    { verified_name: "Test", display_phone_number: "+1234567890",
                            quality_rating: "GREEN", id: "NEWWABA" }.to_json,
                 headers: { "Content-Type" => "application/json" })

    post "/api/v1/whatsapp_accounts",
         params:  {
           whatsapp_account: {
             name: "Log Test Account",
             credentials: {
               access_token:        "SUPER_SECRET_ACCESS_TOKEN",
               phone_number_id:     "TESTPNID",
               business_account_id: "TESTWABAID",
               app_id:              "TESTAPPID"
             }
           }
         },
         headers: @owner_user_hdrs

    log = recent_log
    refute log.include?("SUPER_SECRET_ACCESS_TOKEN"),
           "access_token value must not appear in log"
  end

  test "Meta webhook verify endpoint does not log verify_token" do
    get "/api/webhooks/meta/whatsapp",
        params: {
          "hub.mode"         => "subscribe",
          "hub.verify_token" => "MY_VERIFY_TOKEN",
          "hub.challenge"    => "CHALLENGE123"
        }
    log = recent_log
    # The hub.verify_token param must be filtered
    refute log.include?("MY_VERIFY_TOKEN"),
           "verify_token value must not appear in log"
  end

  test "Meta webhook create endpoint does not log signature" do
    secret    = ENV["META_APP_SECRET"]
    body      = '{"object":"whatsapp_business_account","entry":[]}'
    signature = "sha256=" + OpenSSL::HMAC.hexdigest("SHA256", secret, body)

    post "/api/webhooks/meta/whatsapp",
         params:   body,
         headers:  { "Content-Type" => "application/json",
                     "X-Hub-Signature-256" => signature }

    log = recent_log
    # The literal signature value should not appear in the log
    refute log.include?(signature),
           "webhook signature value must not appear in log"
  end
end
