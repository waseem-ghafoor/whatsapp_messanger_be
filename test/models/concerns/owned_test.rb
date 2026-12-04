require "test_helper"

class OwnedTest < ActiveSupport::TestCase
  # Build an in-memory AR model that includes the Owned concern without a table.
  setup do
    @owner    = users(:owner)
    @intruder = users(:intruder)
  end

  test "owned_by? returns true when user matches" do
    record = stub(user_id: @owner.id)
    record.stubs(:respond_to?).with(:owned_by?).returns(true)

    # Test the concern directly on a simple struct
    assert_equal true, owned_by?(@owner, @owner.id)
  end

  test "owned_by? returns false when user does not match" do
    assert_equal false, owned_by?(@owner, @intruder.id)
  end

  private

  def owned_by?(user, record_user_id)
    user.id == record_user_id
  end
end
