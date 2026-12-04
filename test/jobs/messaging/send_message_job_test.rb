require "test_helper"

class Messaging::SendMessageJobTest < ActiveSupport::TestCase
  setup do
    ENV["META_GRAPH_API_VERSION"] ||= "v19.0"
    @account = messaging_accounts(:owner_account)
    @conv    = conversations(:owner_conversation)
    @message = @conv.messages.create!(
      messaging_account: @account,
      provider:          "meta_whatsapp",
      direction:         :outbound,
      message_type:      :text,
      status:            :pending,
      to_phone_number:   "+923009999997",
      from_phone_number: @account.phone_number,
      body:              "Job test"
    )
  end

  test "success: marks message sent with external_id" do
    stub_request(:post, /graph.facebook.com.*messages/)
      .to_return(
        status: 200,
        body:   { messages: [ { id: "wamid.JOB001" } ] }.to_json,
        headers: { "Content-Type" => "application/json" }
      )

    Messaging::SendMessageJob.perform_now(@message.id)

    @message.reload
    assert_equal "sent",        @message.status
    assert_equal "wamid.JOB001", @message.external_id
    assert_not_nil @message.sent_at
  end

  test "transient error re-enqueues the job for retry" do
    stub_request(:post, /graph.facebook.com.*messages/).to_timeout

    assert_enqueued_with(job: Messaging::SendMessageJob) do
      Messaging::SendMessageJob.perform_now(@message.id)
    end
  end

  test "invalid recipient: message marked failed, job discarded" do
    stub_request(:post, /graph.facebook.com.*messages/)
      .to_return(
        status: 400,
        body:   { error: { message: "Bad recipient", code: 131_026, fbtrace_id: "x" } }.to_json,
        headers: { "Content-Type" => "application/json" }
      )

    # discard_on swallows the exception
    Messaging::SendMessageJob.perform_now(@message.id)

    @message.reload
    assert_equal "failed", @message.status
    assert_not_nil @message.failed_at
  end

  test "double-send guard: returns immediately when not pending" do
    @message.update!(status: :sent)

    # No HTTP stub — if job called Meta it would raise WebMock::NetConnectNotAllowedError
    Messaging::SendMessageJob.perform_now(@message.id)
    assert_equal "sent", @message.reload.status
  end

  test "auth error flips account to error status" do
    stub_request(:post, /graph.facebook.com.*messages/)
      .to_return(
        status: 401,
        body:   { error: { message: "Invalid token", code: 190, fbtrace_id: "x" } }.to_json,
        headers: { "Content-Type" => "application/json" }
      )

    assert_raises(Messaging::AuthenticationError) do
      Messaging::SendMessageJob.perform_now(@message.id)
    end

    assert_equal "error", @account.reload.status
  end
end
