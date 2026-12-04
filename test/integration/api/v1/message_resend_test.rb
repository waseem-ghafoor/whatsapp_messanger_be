require "test_helper"

class Api::V1::MessageResendTest < ActionDispatch::IntegrationTest
  setup do
    @owner = users(:owner)
    @conv  = conversations(:active_conversation)
    @msg   = @conv.messages.create!(
      messaging_account: @conv.messaging_account, provider: "meta_whatsapp",
      direction: :outbound, message_type: :text, body: "Hi", status: :failed,
      error_code: "Messaging::PermanentError", error_message: "boom",
      failed_at: Time.current, external_id: "wamid.old",
      to_phone_number: @conv.contact_phone_number
    )
  end

  def resend(msg = @msg, user: @owner)
    post "/api/v1/conversations/#{msg.conversation_id}/messages/#{msg.id}/resend", headers: auth_headers_for(user)
  end

  test "failed message is reset to pending and re-enqueued" do
    assert_enqueued_with(job: Messaging::SendMessageJob, args: [ @msg.id ]) { resend }
    assert_response :ok
    @msg.reload
    assert @msg.pending?
    assert_nil @msg.error_message
    assert_nil @msg.external_id
  end

  test "non-failed message cannot be resent" do
    @msg.update!(status: :sent)
    assert_no_enqueued_jobs { resend }
    assert_response :unprocessable_entity
    assert_equal "NOT_RETRYABLE", json_body.dig("errors", "code")
  end

  test "resend refused once the 24h window has closed" do
    @conv.update!(last_inbound_at: 25.hours.ago)
    assert_no_enqueued_jobs { resend }
    assert_equal "OUTSIDE_SERVICE_WINDOW", json_body.dig("errors", "code")
  end

  test "another tenant cannot resend" do
    resend(user: users(:intruder))
    assert_includes [ 403, 404 ], response.status
    assert @msg.reload.failed?
  end
end
