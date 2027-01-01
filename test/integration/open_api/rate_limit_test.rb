require "test_helper"

# The test cache is a null store whose counter is always nil, so the limit is
# never compared. These tests return a real count, as Redis does in production.
class OpenApi::RateLimitTest < ActionDispatch::IntegrationTest
  test "a request under the limit succeeds" do
    stub_request_count(1)

    get "/open_api/v1/ping"

    assert_response :ok
  end

  test "a request over the limit gets the 429 error envelope" do
    stub_request_count(1_000_000)

    get "/open_api/v1/ping"

    assert_response :too_many_requests
    assert_equal "RATE_LIMITED", json_response["error"]["code"]
  end

  private

  def stub_request_count(count)
    OpenApi::V1::BaseController.cache_store.stubs(:increment).returns(count)
  end
end
