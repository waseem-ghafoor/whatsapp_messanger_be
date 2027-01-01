require "test_helper"

class InboxChannelTest < ActionCable::Channel::TestCase
  test "streams only the user's own organization, whatever the client asks for" do
    other = organizations_of(:intruder)
    stub_connection current_user: users(:owner)
    subscribe organization_id: other

    assert subscription.confirmed?
    own = organizations_of(:owner)
    assert_equal [ Realtime.organization_stream(own), Realtime.user_stream(users(:owner).id, own) ].sort,
                 subscription.streams.sort
  end

  test "rejects a user without an organization" do
    users(:owner).memberships.delete_all
    stub_connection current_user: users(:owner)
    subscribe
    assert subscription.rejected?
  end

  private

  def organizations_of(name) = users(name).current_organization.id
end
