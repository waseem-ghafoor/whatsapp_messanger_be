require "test_helper"

class Messaging::Providers::ThreeSixtyDialog::ClientTest < ActiveSupport::TestCase
  setup do
    creds = Messaging::Providers::ThreeSixtyDialog::Credentials.new(
      "api_key"         => "test_360_key",
      "phone_number_id" => "222222222222222"
    )
    @client = Messaging::Providers::ThreeSixtyDialog::Client.new(creds)
  end

  test "send_text succeeds" do
    stub_request(:post, /waba-v2\.360dialog\.io.*messages/)
      .to_return(
        status:  200,
        body:    { messages: [ { id: "wamid.360abc" } ] }.to_json,
        headers: { "Content-Type" => "application/json" }
      )

    resp = @client.send_text(to: "+923001234567", body: "Hello")
    assert_equal "wamid.360abc", resp.dig("messages", 0, "id")
  end

  test "returns AuthenticationError on 401" do
    stub_request(:post, /waba-v2\.360dialog\.io.*messages/)
      .to_return(
        status:  401,
        body:    { meta: { developer_message: "Invalid API key", http_code: 401 } }.to_json,
        headers: { "Content-Type" => "application/json" }
      )

    assert_raises(Messaging::AuthenticationError) do
      @client.send_text(to: "+923001234567", body: "Hello")
    end
  end

  test "returns RateLimitedError on 429" do
    stub_request(:post, /waba-v2\.360dialog\.io.*messages/)
      .to_return(
        status:  429,
        body:    { meta: { developer_message: "Rate limit exceeded", http_code: 429 } }.to_json,
        headers: { "Content-Type" => "application/json" }
      )

    assert_raises(Messaging::RateLimitedError) do
      @client.send_text(to: "+923001234567", body: "Hello")
    end
  end

  test "returns TransientError on 500" do
    stub_request(:post, /waba-v2\.360dialog\.io.*messages/)
      .to_return(
        status:  500,
        body:    { meta: { developer_message: "Internal server error", http_code: 500 } }.to_json,
        headers: { "Content-Type" => "application/json" }
      )

    assert_raises(Messaging::TransientError) do
      @client.send_text(to: "+923001234567", body: "Hello")
    end
  end

  test "returns PermanentError on 400" do
    stub_request(:post, /waba-v2\.360dialog\.io.*messages/)
      .to_return(
        status:  400,
        body:    { meta: { developer_message: "Bad request", http_code: 400 } }.to_json,
        headers: { "Content-Type" => "application/json" }
      )

    assert_raises(Messaging::PermanentError) do
      @client.send_text(to: "+923001234567", body: "Hello")
    end
  end
end
