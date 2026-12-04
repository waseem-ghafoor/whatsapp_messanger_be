require "test_helper"

class MessageTest < ActiveSupport::TestCase
  setup do
    @message = messages(:owner_message)
  end

  test "apply_status! ignores lower rank status" do
    @message.update!(status: "read")
    @message.apply_status!(:sent, occurred_at: Time.current)
    assert_equal "read", @message.reload.status
  end

  test "apply_status! advances status and stamps timestamp" do
    @message.update!(status: "sent", delivered_at: nil)
    @message.apply_status!(:delivered, occurred_at: Time.current)
    assert_equal "delivered", @message.reload.status
    assert_not_nil @message.delivered_at
  end

  test "apply_status! failed records error info and failed_at" do
    t = Time.current
    @message.apply_status!(:failed, occurred_at: t, error: { code: "131026", message: "Bad number" })
    @message.reload
    assert_equal "failed", @message.status
    assert_equal "131026",    @message.error_code
    assert_equal "Bad number", @message.error_message
    assert_not_nil @message.failed_at
  end

  test "apply_status! failed is idempotent once terminal" do
    @message.update!(status: "failed")
    @message.apply_status!(:failed, occurred_at: Time.current, error: { code: "new", message: "new" })
    assert_nil @message.reload.error_code
  end

  test "unique constraint on (provider, external_id)" do
    duplicate = Message.new(
      conversation:      @message.conversation,
      messaging_account: @message.messaging_account,
      provider:          @message.provider,
      external_id:       @message.external_id,
      direction:         "outbound",
      message_type:      "text",
      status:            "sent",
      body:              "dup"
    )
    assert_raises(ActiveRecord::RecordNotUnique) { duplicate.save!(validate: false) }
  end
end
