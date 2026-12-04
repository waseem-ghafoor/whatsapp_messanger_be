require "test_helper"

class TenancyTest < ActiveSupport::TestCase
  setup do
    @owner_org    = organizations(:owner_org)
    @intruder_org = organizations(:intruder_org)
    @owner_ctx    = PunditContext.new(users(:owner),    @owner_org,    memberships(:owner_membership))
    @intruder_ctx = PunditContext.new(users(:intruder), @intruder_org, memberships(:intruder_membership))
  end

  # ── MessagingAccount ────────────────────────────────────────────────────────

  test "MessagingAccount for_owner hides other tenant's accounts" do
    visible = MessagingAccount.for_owner(@owner_org)
    assert_includes     visible, messaging_accounts(:owner_account)
    assert_not_includes visible, messaging_accounts(:intruder_account)
  end

  test "MessagingAccountPolicy::Scope resolves to owner org's accounts only" do
    scope = MessagingAccountPolicy::Scope.new(@owner_ctx, MessagingAccount.all).resolve
    assert_includes     scope, messaging_accounts(:owner_account)
    assert_not_includes scope, messaging_accounts(:intruder_account)
  end

  # ── Conversation ────────────────────────────────────────────────────────────

  test "Conversation for_owner hides other tenant's conversations" do
    visible = Conversation.for_owner(@owner_org)
    assert_includes     visible, conversations(:owner_conversation)
    assert_not_includes visible, conversations(:intruder_conversation)
  end

  test "ConversationPolicy::Scope resolves to owner org's conversations only" do
    scope = ConversationPolicy::Scope.new(@owner_ctx, Conversation.all).resolve
    assert_includes     scope, conversations(:owner_conversation)
    assert_not_includes scope, conversations(:intruder_conversation)
  end

  # ── Message ─────────────────────────────────────────────────────────────────

  test "MessagePolicy::Scope resolves to owner org's messages only" do
    scope = MessagePolicy::Scope.new(@owner_ctx, Message.all).resolve
    assert_includes     scope, messages(:owner_message)
    assert_not_includes scope, messages(:intruder_message)
  end

  # ── Organization isolation ──────────────────────────────────────────────────

  test "owned_by? returns true for matching organization" do
    account = messaging_accounts(:owner_account)
    assert account.owned_by?(@owner_org)
    assert_not account.owned_by?(@intruder_org)
  end

  # ── Role checks ─────────────────────────────────────────────────────────────

  test "PunditContext owner? returns true for owner role" do
    assert @owner_ctx.owner?
  end

  test "PunditContext admin? returns true for owner (admin includes owner)" do
    assert @owner_ctx.admin?
  end

  test "PunditContext member? returns true for owner" do
    assert @owner_ctx.member?
  end

  test "member role cannot create API applications via policy" do
    member_membership = Membership.new(role: "member", user: users(:owner), organization: @owner_org)
    member_ctx = PunditContext.new(users(:owner), @owner_org, member_membership)
    policy = ApiApplicationPolicy.new(member_ctx, ApiApplication.new)
    assert_not policy.create?
  end
end
