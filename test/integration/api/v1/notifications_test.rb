require "test_helper"

module Api
  module V1
    class NotificationsTest < ActionDispatch::IntegrationTest
      include ActionCable::TestHelper

      setup do
        @owner        = users(:owner)
        @org          = @owner.current_organization
        @conversation = conversations(:owner_conversation)
        @headers      = auth_headers_for(@owner)
      end

      test "an inbound message notifies every member once and is pushed live" do
        teammate = create_member
        messages = capture_broadcasts(Realtime.user_stream(@owner.id, @org.id)) do
          2.times { receive_message("wamid.n1", "Hi there") }
        end

        assert_equal [ @owner.id, teammate.id ].sort, Notification.pluck(:user_id).sort
        assert_equal [ "notification.created" ], messages.map { |m| m["type"] }
        assert_equal 1, messages.first["unread_count"]
        assert_equal "Hi there", messages.first.dig("notification", "preview")
      end

      test "an inbound message and a status change are pushed to the organization" do
        stream = Realtime.organization_stream(@org.id)
        receive_message("wamid.n1", "Hi")
        assert_includes broadcasts(stream).map { |b| JSON.parse(b)["type"] }, "message.changed"

        outbound = @conversation.messages.create!(messaging_account: @conversation.messaging_account,
                                                  provider: "meta_whatsapp", direction: :outbound, body: "Yo")
        assert_broadcasts(stream, 1) { outbound.apply_status!(:sent, occurred_at: Time.current) }
      end

      test "a failing broadcast does not lose the message" do
        ActionCable.server.stubs(:broadcast).raises(Errno::ECONNREFUSED)
        assert_difference("Message.count", 1) { receive_message("wamid.n1", "Hi") }
      end

      test "lists details newest first, paginated, with the unread count" do
        @conversation.update!(metadata: { "contact_avatar_url" => "https://cdn.example/a.jpg" })
        3.times { |i| notify("m#{i}", at: i.minutes.from_now) }

        get "/api/v1/notifications", params: { per_page: 2 }, headers: @headers
        assert_response :ok
        body = response.parsed_body
        assert_equal %w[m2 m1], body["data"].map { |n| n["preview"] }
        assert_equal({ "current_page" => 1, "per_page" => 2, "total_entries" => 3, "total_pages" => 2, "unread_count" => 3 },
                     body["meta"])
        first = body["data"].first
        assert_equal [ "Test Contact", "https://cdn.example/a.jpg", "whatsapp", "Owner Business", @conversation.id ],
                     first.values_at("contact_name", "contact_avatar_url", "channel", "account_name", "conversation_id")

        get "/api/v1/notifications", params: { per_page: 2, page: 2 }, headers: @headers
        assert_equal %w[m0], response.parsed_body["data"].map { |n| n["preview"] }
      end

      test "marks one read, then all" do
        one = notify("a")
        notify("b")
        notify("c")

        patch "/api/v1/notifications/#{one.id}/read", headers: @headers
        assert_equal 2, response.parsed_body.dig("data", "unread_count")
        assert one.reload.read_at

        post "/api/v1/notifications/read_all", headers: @headers
        assert_equal 0, response.parsed_body.dig("data", "unread_count")
        assert_equal 0, Notification.unread.count
      end

      test "opening the conversation reads its notifications, for that user only" do
        mine   = notify("a")
        theirs = notify("b", user: create_member)

        pushed = capture_broadcasts(Realtime.user_stream(@owner.id, @org.id)) do
          get "/api/v1/conversations/#{@conversation.id}", headers: @headers
        end
        assert mine.reload.read_at
        assert_nil theirs.reload.read_at
        assert_equal [ "notifications.read", 0 ], pushed.sole.values_at("type", "unread_count")
      end

      test "another user's notifications are neither listed nor markable" do
        mine    = notify("a")
        headers = auth_headers_for(users(:intruder))

        get "/api/v1/notifications", headers: headers
        assert_empty response.parsed_body["data"]
        patch "/api/v1/notifications/#{mine.id}/read", headers: headers
        assert_response :not_found
        post "/api/v1/notifications/read_all", headers: headers
        assert_nil mine.reload.read_at
      end

      test "the socket token needs a signed-in user" do
        post "/api/v1/cable_token"
        assert_response :unauthorized

        post "/api/v1/cable_token", headers: @headers
        token = response.parsed_body.dig("data", "token")
        assert_equal @owner, User.find_signed(token, purpose: :cable)
      end

      private

      def create_member
        user = User.create!(first_name: "Team", last_name: "Mate", email: "mate@example.com", password: "Password1!")
        Membership.create!(organization: @org, user: user, role: "member")
        user
      end

      def receive_message(wamid, body)
        event  = ProviderWebhookEvent.create!(provider: "meta_whatsapp", payload: {}, status: :pending, received_at: Time.current)
        parsed = Messaging::Providers::BaseWebhookParser::ParsedMessage.new(
          account_phone_number_id: @conversation.messaging_account.external_number_id,
          from_phone: @conversation.contact_phone_number, wamid: wamid, type: "text", body: body,
          timestamp: Time.current, raw_message: {}, contact_name: nil
        )
        Messaging::ProcessInboundEvent.call(event, parsed)
      end

      def notify(body, user: @owner, at: Time.current)
        message = @conversation.messages.create!(messaging_account: @conversation.messaging_account,
                                                 provider: "meta_whatsapp", direction: :inbound,
                                                 status: :received, body: body)
        Notification.create!(organization: @org, user: user, conversation: @conversation, message: message, created_at: at)
      end
    end
  end
end
