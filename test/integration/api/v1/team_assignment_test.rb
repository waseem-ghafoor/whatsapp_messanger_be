require "test_helper"

class Api::V1::TeamAssignmentTest < ActionDispatch::IntegrationTest
  setup do
    @owner   = users(:owner)
    @org     = organizations(:owner_org) rescue Organization.find("A0000000-0000-0000-0000-000000000001")
    @account = messaging_accounts(:owner_account)
    @convo   = conversations(:owner_conversation)
    @members = 3.times.map { |i| make_member("agent#{i}", "member") }
  end

  def make_member(name, role)
    u = User.create!(email: "#{name}@example.com", password: "Password1!", first_name: name,
                     confirmed_at: Time.current)
    Membership.create!(organization: @org, user: u, role: role)
    u
  end

  def new_convo(phone)
    Conversation.create!(messaging_account: @account, contact_phone_number: phone)
  end

  def team_with(strategy)
    t = @org.teams.create!(name: "T-#{strategy}", assignment_strategy: strategy)
    @members.each { |m| t.team_memberships.create!(user: m) }
    t
  end

  test "admin creates a team with members and sees its queue" do
    post "/api/v1/teams", headers: auth_headers_for(@owner),
         params: { team: { name: "Support", assignment_strategy: "round_robin", member_ids: @members.map(&:id) } }
    assert_response :created
    team_id = json_body["data"]["id"]
    assert_equal 3, json_body["data"]["members"].size

    patch "/api/v1/conversations/#{@convo.id}/assign", headers: auth_headers_for(@owner),
          params: { team_id: team_id }
    assert_response :ok

    get "/api/v1/conversations", params: { team_id: team_id }, headers: auth_headers_for(@owner)
    assert_equal [ @convo.id ], json_body["data"].map { |c| c["id"] }
  end

  test "assign to me appears under mine" do
    patch "/api/v1/conversations/#{@convo.id}/assign", headers: auth_headers_for(@owner),
          params: { user_id: @owner.id }
    assert_response :ok
    get "/api/v1/conversations", params: { assigned_user_id: @owner.id }, headers: auth_headers_for(@owner)
    assert_includes json_body["data"].map { |c| c["id"] }, @convo.id
  end

  test "round robin spreads three inbound conversations in order" do
    team = team_with("round_robin")
    @org.routing_rules.create!(name: "r", conditions: [ { field: "any" } ], action: { type: "assign_team", team_id: team.id })
    assigned = %w[+1001 +1002 +1003].map { |p| c = new_convo(p); Conversations::AutoAssign.call(c); c.reload.assigned_user_id }
    assert_equal @members.map(&:id).sort, assigned
    c4 = new_convo("+1004"); Conversations::AutoAssign.call(c4)
    assert_equal assigned.first, c4.reload.assigned_user_id
  end

  test "load balanced picks member with fewest open chats" do
    team = team_with("load_balanced")
    ids = @members.map(&:id).sort
    2.times { |i| new_convo("+200#{i}").update!(assigned_user_id: ids[0], status: :open) }
    1.times { new_convo("+2010").update!(assigned_user_id: ids[1], status: :open) }
    c = new_convo("+2020")
    c.update!(team: team)
    Conversations::AutoAssign.call(c)
    assert_equal ids[2], c.reload.assigned_user_id
  end

  test "routing rule targeting a team puts the conversation in that team" do
    team = @org.teams.create!(name: "Sales")
    @org.routing_rules.create!(name: "r", conditions: [ { field: "channel", value: "whatsapp" } ],
                               action: { type: "assign_team", team_id: team.id })
    c = new_convo("+3001")
    Conversations::AutoAssign.call(c)
    assert_equal team.id, c.reload.team_id
    assert_nil c.assigned_user_id
  end

  test "cross-org assignment is rejected" do
    intruder = users(:intruder)
    patch "/api/v1/conversations/#{@convo.id}/assign", headers: auth_headers_for(@owner),
          params: { user_id: intruder.id }
    assert_response :unprocessable_entity
    assert_nil @convo.reload.assigned_user_id

    other_team = Organization.find("A0000000-0000-0000-0000-000000000002").teams.create!(name: "X")
    patch "/api/v1/conversations/#{@convo.id}/assign", headers: auth_headers_for(@owner),
          params: { team_id: other_team.id }
    assert_response :unprocessable_entity

    patch "/api/v1/conversations/#{@convo.id}/assign", headers: auth_headers_for(intruder),
          params: { user_id: intruder.id }
    assert_includes [ 403, 404 ], response.status
  end

  test "viewers cannot assign" do
    viewer = make_member("viewer", "viewer")
    patch "/api/v1/conversations/#{@convo.id}/assign", headers: auth_headers_for(viewer),
          params: { user_id: viewer.id }
    assert_response :forbidden
  end

  test "routing rule with assign_team can be created through the API" do
    team = @org.teams.create!(name: "Via API")
    post "/api/v1/routing_rules", headers: auth_headers_for(@owner),
         params: { routing_rule: { name: "r", conditions: [ { field: "any" } ],
                                   action: { type: "assign_team", team_id: team.id } } }
    assert_response :created
    assert_equal team.id, json_body["data"]["action"]["team_id"]
    assert_equal "any", json_body["data"]["conditions"][0]["field"]
  end
end
