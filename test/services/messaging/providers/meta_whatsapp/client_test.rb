require "test_helper"

class Messaging::Providers::MetaWhatsapp::ClientTest < ActiveSupport::TestCase
  setup do
    ENV["META_GRAPH_API_VERSION"] ||= "v19.0"

    creds = Messaging::Providers::MetaWhatsapp::Credentials.new(
      "access_token"        => "test_token",
      "phone_number_id"     => "12345",
      "business_account_id" => "67890",
      "app_id"              => "11111"
    )
    @client = Messaging::Providers::MetaWhatsapp::Client.new(creds)
  end

  test "send_text succeeds" do
    stub_request(:post, /graph.facebook.com.*messages/)
      .to_return(
        status: 200,
        body:   { messages: [ { id: "wamid.abc" } ] }.to_json,
        headers: { "Content-Type" => "application/json" }
      )

    resp = @client.send_text(to: "+923001234567", body: "Hello")
    assert_equal "wamid.abc", resp.dig("messages", 0, "id")
  end

  test "upload_media posts the file as multipart to /media" do
    stub = stub_request(:post, %r{graph.facebook.com/v[\d.]+/12345/media})
      .with { |req| req.headers["Content-Type"].start_with?("multipart/form-data") }
      .to_return(status: 200, body: { id: "media-1" }.to_json,
                 headers: { "Content-Type" => "application/json" })

    resp = @client.upload_media(io: StringIO.new("PNGDATA"), filename: "logo.png", content_type: "image/png")

    assert_equal "media-1", resp["id"]
    assert_requested stub
  end

  test "returns AuthenticationError on 401" do
    stub_request(:post, /graph.facebook.com.*messages/)
      .to_return(
        status: 401,
        body:   { error: { message: "Invalid token", code: 190, fbtrace_id: "abc" } }.to_json,
        headers: { "Content-Type" => "application/json" }
      )

    assert_raises(Messaging::AuthenticationError) do
      @client.send_text(to: "+923001234567", body: "Hello")
    end
  end

  test "returns RateLimitedError on 429 / code 4" do
    stub_request(:post, /graph.facebook.com.*messages/)
      .to_return(
        status: 429,
        body:   { error: { message: "Rate limit hit", code: 4, fbtrace_id: "abc" } }.to_json,
        headers: { "Content-Type" => "application/json" }
      )

    assert_raises(Messaging::RateLimitedError) do
      @client.send_text(to: "+923001234567", body: "Hello")
    end
  end

  test "returns TransientError on 500" do
    stub_request(:post, /graph.facebook.com.*messages/)
      .to_return(status: 500, body: "Internal Server Error", headers: {})

    assert_raises(Messaging::TransientError) do
      @client.send_text(to: "+923001234567", body: "Hello")
    end
  end

  test "returns TransientError on timeout" do
    stub_request(:post, /graph.facebook.com.*messages/).to_timeout

    assert_raises(Messaging::TransientError) do
      @client.send_text(to: "+923001234567", body: "Hello")
    end
  end

  test "returns TransientError on malformed JSON" do
    stub_request(:post, /graph.facebook.com.*messages/)
      .to_return(status: 200, body: "not-json", headers: {})

    assert_raises(Messaging::TransientError) do
      @client.send_text(to: "+923001234567", body: "Hello")
    end
  end
end
