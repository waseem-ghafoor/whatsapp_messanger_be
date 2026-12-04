require "test_helper"

class OpenApi::EnvelopeTest < ActionDispatch::IntegrationTest
  test "GET /open_api/v1/ping returns success envelope" do
    get "/open_api/v1/ping"

    assert_response :ok
    body = json_response
    assert_equal true, body["success"]
    assert_equal "pong", body["message"]
    assert body.key?("data")
  end

  test "success envelope does not include an error key" do
    get "/open_api/v1/ping"
    body = json_response
    assert_not body.key?("error"), "success response must not contain 'error'"
  end

  test "forced failure (missing token) returns error envelope with error.code" do
    get "/open_api/v1/conversations"

    assert_response :unauthorized
    body = json_response
    assert_equal false, body["success"]
    assert body["message"].present?
    assert body["error"]["code"].present?, "error envelope must carry error.code"
    assert_equal "INVALID_TOKEN", body["error"]["code"]
    assert body["error"].key?("details")
    # Observed today: the envelope emits BOTH `error` and `errors` (empty hash).
    assert_equal({}, body["errors"])
  end
end
