require "test_helper"

# Regression: the action used to be named `config`, which overrode
# ActionController#config and made rendering recurse until SystemStackError,
# tying up a server thread every time the WhatsApp connect dialog opened.
class Api::V1::EmbeddedSignupConfigTest < ActionDispatch::IntegrationTest
  test "GET embedded_signup/config returns public Meta ids" do
    get "/api/v1/whatsapp_accounts/embedded_signup/config.json", headers: auth_headers_for(users(:owner))

    assert_response :ok
    assert json_body["data"].key?("app_id")
    assert json_body["data"].key?("config_id")
    refute json_body["data"].key?("app_secret")
  end

  test "GET embedded_signup/config requires auth" do
    get "/api/v1/whatsapp_accounts/embedded_signup/config.json"
    assert_response :unauthorized
  end
end
