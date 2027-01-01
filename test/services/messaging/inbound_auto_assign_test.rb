require "test_helper"

module Messaging
  class InboundAutoAssignTest < ActiveSupport::TestCase
    Parser = Providers::MetaWhatsapp::WebhookParser

    setup do
      @account = messaging_accounts(:owner_account)
      @org     = Organization.find(@account.organization_id)
      @members = 3.times.map do |i|
        u = User.create!(email: "inb#{i}@example.com", password: "Password1!", first_name: "Inb#{i}", confirmed_at: Time.current)
        Membership.create!(organization: @org, user: u, role: "member")
        u
      end
    end

    def receive(n)
      payload = JSON.parse(file_fixture("meta/inbound_text.json").read)
      msg = payload["entry"][0]["changes"][0]["value"]["messages"][0]
      msg["from"] = "9230055500#{n}1"
      msg["id"]   = "wamid.auto#{n}"
      payload["entry"][0]["changes"][0]["value"]["contacts"][0]["wa_id"] = msg["from"]
      event = ProviderWebhookEvent.create!(provider: "meta_whatsapp", payload: {}, status: :pending, received_at: Time.current)
      ProcessInboundEvent.call(event, Parser.call(payload).first)
      Conversation.find_by!(messaging_account: @account, contact_phone_number: msg["from"])
    end

    def team_with_rule(strategy)
      team = @org.teams.create!(name: "Inbound #{strategy}", assignment_strategy: strategy)
      @members.each { |m| team.team_memberships.create!(user: m) }
      @org.routing_rules.create!(name: "to team", conditions: [ { field: "any" } ],
                                 action: { type: "assign_team", team_id: team.id })
      team
    end

    test "inbound events round-robin three new conversations across three members in order" do
      team = team_with_rule("round_robin")
      assigned = (1..3).map { |n| receive(n).assigned_user_id }
      assert_equal @members.map(&:id).sort, assigned
      assert_equal team.id, Conversation.find_by!(contact_phone_number: "923005550011").team_id
      assert_equal assigned.first, receive(4).assigned_user_id
    end

    test "inbound event with assign_team rule puts conversation in that team" do
      team = @org.teams.create!(name: "Sales")
      @org.routing_rules.create!(name: "r", conditions: [ { field: "channel", value: "whatsapp" } ],
                                 action: { type: "assign_team", team_id: team.id })
      conv = receive(9)
      assert_equal team.id, conv.team_id
      assert_nil conv.assigned_user_id
    end
  end
end
