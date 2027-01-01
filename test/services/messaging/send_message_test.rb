require "test_helper"

class Messaging::SendMessageTest < ActiveSupport::TestCase
  setup do
    @account = messaging_accounts(:owner_account)
  end

  test "returns failure when account is not sendable" do
    @account.update!(status: :disconnected)

    result = Messaging::SendMessage.call(account: @account, to: "+923009999998", body: "Hi")
    assert result.failure?
    assert_equal "WHATSAPP_NOT_CONNECTED", result.code
  end

  test "returns failure for invalid phone number" do
    result = Messaging::SendMessage.call(account: @account, to: "not-a-number", body: "Hi")
    assert result.failure?
    assert_equal "INVALID_PHONE_NUMBER", result.code
  end

  test "returns failure when sending to own number" do
    result = Messaging::SendMessage.call(account: @account, to: @account.phone_number, body: "Hi")
    assert result.failure?
    assert_equal "INVALID_PHONE_NUMBER", result.code
  end

  test "returns failure for blank body" do
    result = Messaging::SendMessage.call(account: @account, to: "+923009999998", body: "")
    assert result.failure?
    assert_equal "INVALID_MESSAGE", result.code
  end

  test "returns failure for body exceeding 4096 chars" do
    result = Messaging::SendMessage.call(account: @account, to: "+923009999998", body: "x" * 4097)
    assert result.failure?
    assert_equal "INVALID_MESSAGE", result.code
  end

  test "creates pending message and enqueues job without HTTP call" do
    # active_conversation fixture has last_inbound_at 1 hour ago for this number
    assert_difference "Message.count", 1 do
      assert_enqueued_with(job: Messaging::SendMessageJob) do
        result = Messaging::SendMessage.call(
          account: @account,
          to:      "+923009999998",
          body:    "Hello"
        )
        assert result.success?
        assert_equal "pending", result.data.status
      end
    end
  end

  test "can reply to a contact whose webhook number has no plus sign" do
    conversation = Conversation.create!(messaging_account: @account, contact_phone_number: "923226451585",
                                        last_inbound_at: 2.minutes.ago)

    assert_no_difference "Conversation.count" do
      result = Messaging::SendMessage.call(account: @account, to: conversation.contact_phone_number, body: "Hello")
      assert result.success?, result.message
      assert_equal conversation, result.data.conversation
      assert_equal "+923226451585", result.data.to_phone_number
    end
  end

  test "attaches the converted audio, not the browser recording" do
    converted = Tempfile.new([ "voice", ".ogg" ], binmode: true)
    converted.write("OggS converted"); converted.rewind
    upload = Rack::Test::UploadedFile.new(StringIO.new("mp4 opus"), "audio/mp4", original_filename: "voice-1.m4a")
    Messaging::AudioTranscoder.expects(:call)
      .with(file: upload, provider: @account.provider, filename: "voice-1.m4a")
      .returns(Messaging::AudioTranscoder::Output.new(io: converted, filename: "voice-1.ogg", content_type: "audio/ogg"))

    result = Messaging::SendMessage.call(account: @account, to: "+923009999998", type: "audio",
                                         media: { file: upload, filename: "voice-1.m4a", caption: "ignored" })

    assert result.success?
    medium = result.data.message_medium
    assert_equal "audio/ogg", medium.file.blob.content_type
    assert_equal "voice-1.ogg", medium.filename
    assert_nil medium.caption
    assert_equal "OggS converted", medium.file.download
  end

  test "returns MEDIA_CONVERSION_FAILED and sends nothing when audio can't be converted" do
    upload = Rack::Test::UploadedFile.new(StringIO.new("junk"), "audio/mp4", original_filename: "voice-1.m4a")
    Messaging::AudioTranscoder.stubs(:call).raises(Messaging::AudioTranscoder::Error, "Audio conversion failed: bad input")

    assert_no_difference "Message.count" do
      result = Messaging::SendMessage.call(account: @account, to: "+923009999998", type: "audio",
                                           media: { file: upload, filename: "voice-1.m4a" })
      assert result.failure?
      assert_equal "MEDIA_CONVERSION_FAILED", result.code
    end
  end

  test "returns OUTSIDE_SERVICE_WINDOW when no conversation exists" do
    result = Messaging::SendMessage.call(account: @account, to: "+19005550001", body: "Hi")
    assert result.failure?
    assert_equal "OUTSIDE_SERVICE_WINDOW", result.code
  end

  test "returns OUTSIDE_SERVICE_WINDOW when last inbound was over 24h ago" do
    conversation = Conversation.find_or_create_by!(
      messaging_account: @account,
      contact_phone_number: "+19005550002"
    )
    conversation.update!(last_inbound_at: 25.hours.ago)

    result = Messaging::SendMessage.call(account: @account, to: "+19005550002", body: "Hi")
    assert result.failure?
    assert_equal "OUTSIDE_SERVICE_WINDOW", result.code
  end

  test "template messages bypass service window check" do
    # No conversation exists for this number, but template should still succeed
    assert_enqueued_with(job: Messaging::SendMessageJob) do
      result = Messaging::SendMessage.call(
        account:  @account,
        to:       "+19005550003",
        type:     "template",
        template: { name: "hello_world", language: "en_US", components: [] }
      )
      assert result.success?
      assert_equal "template", result.data.message_type
    end
  end

  test "image message by URL enqueues job" do
    # active_conversation fixture has last_inbound_at 1 hour ago
    assert_difference "MessageMedium.count", 1 do
      assert_enqueued_with(job: Messaging::SendMessageJob) do
        result = Messaging::SendMessage.call(
          account: @account,
          to:      "+923009999998",
          type:    "image",
          media:   { url: "https://example.com/photo.jpg", caption: "Look at this" }
        )
        assert result.success?
        assert_equal "image", result.data.message_type
        assert_not_nil result.data.message_medium
        assert_equal "https://example.com/photo.jpg", result.data.message_medium.url
        assert_equal "Look at this", result.data.message_medium.caption
      end
    end
  end

  test "image message without url or file returns INVALID_MESSAGE" do
    result = Messaging::SendMessage.call(
      account: @account,
      to:      "+923009999998",
      type:    "image",
      media:   {}
    )
    assert result.failure?
    assert_equal "INVALID_MESSAGE", result.code
  end

  test "messenger reply uses the raw PSID and the existing conversation" do
    @account.update!(channel: :facebook_messenger, provider: :meta_messenger)
    psid = "24937581926354871"
    conversation = Conversation.create!(messaging_account: @account, contact_phone_number: psid,
                                        last_inbound_at: 1.hour.ago)

    assert_no_difference "Conversation.count" do
      assert_enqueued_with(job: Messaging::SendMessageJob) do
        result = Messaging::SendMessage.call(account: @account, to: psid, body: "Thanks!")
        assert result.success?, result.message
        assert_equal psid, result.data.to_phone_number
        assert_equal conversation.id, result.data.conversation_id
      end
    end
  end

  test "messenger reply outside the 24h window is refused" do
    @account.update!(channel: :facebook_messenger, provider: :meta_messenger)
    Conversation.create!(messaging_account: @account, contact_phone_number: "24937581926354872",
                         last_inbound_at: 25.hours.ago)

    result = Messaging::SendMessage.call(account: @account, to: "24937581926354872", body: "Hi")
    assert_equal "OUTSIDE_SERVICE_WINDOW", result.code
  end

  test "messenger reply with a malformed recipient id is refused" do
    @account.update!(channel: :facebook_messenger, provider: :meta_messenger)

    result = Messaging::SendMessage.call(account: @account, to: "bad id!", body: "Hi")
    assert_equal "INVALID_PHONE_NUMBER", result.code
  end
end
