require "test_helper"

class ConversationTest < ActiveSupport::TestCase
  test "unique index on (messaging_account_id, contact_phone_number)" do
    existing = conversations(:owner_conversation)

    assert_raises(ActiveRecord::RecordNotUnique) do
      Conversation.new(messaging_account: existing.messaging_account,
                       contact_phone_number: existing.contact_phone_number).save!(validate: false)
    end
  end

  test "requires contact_phone_number" do
    conversation = Conversation.new(messaging_account: messaging_accounts(:owner_account))
    assert_not conversation.valid?
  end

  test "delegates user to messaging_account" do
    assert_equal users(:owner), conversations(:owner_conversation).user
  end

  test "touch_last_message! stamps last_message_at and inbound time" do
    conversation = conversations(:owner_conversation)
    message = messages(:owner_message)
    conversation.touch_last_message!(message)

    assert_equal message.created_at.to_i, conversation.reload.last_message_at.to_i
  end
end
