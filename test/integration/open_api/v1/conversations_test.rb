require "test_helper"

module OpenApi
  module V1
    class ConversationsTest < ActionDispatch::IntegrationTest
      test "GET /conversations returns only owner's conversations" do
        get "/open_api/v1/conversations",
            headers: api_token_headers(OWNER_RAW_TOKEN)
        assert_response :ok
        ids = json_response["data"].map { |c| c["id"] }
        assert_includes ids, conversations(:owner_conversation).id
        assert_not_includes ids, conversations(:intruder_conversation).id
      end

      test "GET /conversations/:id returns owner's conversation" do
        get "/open_api/v1/conversations/#{conversations(:owner_conversation).id}",
            headers: api_token_headers(OWNER_RAW_TOKEN)
        assert_response :ok
        assert_equal conversations(:owner_conversation).id, json_response.dig("data", "id")
      end

      test "intruder cannot access owner's conversation" do
        get "/open_api/v1/conversations/#{conversations(:owner_conversation).id}",
            headers: api_token_headers(INTRUDER_RAW_TOKEN)
        assert_response :not_found
      end

      test "GET /conversations/:id/messages returns messages in that conversation" do
        get "/open_api/v1/conversations/#{conversations(:owner_conversation).id}/messages",
            headers: api_token_headers(OWNER_RAW_TOKEN)
        assert_response :ok
        assert json_response["data"].is_a?(Array)
      end

      test "pagination meta is included" do
        get "/open_api/v1/conversations", headers: api_token_headers(OWNER_RAW_TOKEN)
        assert json_response["meta"].key?("current_page")
        assert json_response["meta"].key?("total_entries")
      end
    end
  end
end
