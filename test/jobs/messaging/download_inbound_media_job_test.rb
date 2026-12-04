require "test_helper"

module Messaging
  class DownloadInboundMediaJobTest < ActiveJob::TestCase
    setup do
      # Create a fresh inbound message so there is no fixture medium attached
      account      = messaging_accounts(:owner_account)
      conversation = conversations(:owner_conversation)
      @message = conversation.messages.create!(
        messaging_account: account,
        provider:          "meta_whatsapp",
        external_id:       "wamid.media_test_#{SecureRandom.hex(4)}",
        direction:         :inbound,
        message_type:      :image,
        status:            :received,
        from_phone_number: "+923009999999",
        to_phone_number:   account.phone_number,
        body:              "[image message]"
      )
      @medium = @message.create_message_medium!(
        provider_media_id: "meta_123",
        mime_type:         nil,
        filename:          "photo.jpg"
      )
    end

    test "skips if medium not found" do
      assert_nothing_raised do
        Messaging::DownloadInboundMediaJob.perform_now("00000000-0000-0000-0000-000000000000")
      end
    end

    test "skips if file already attached" do
      @medium.file.attach(
        io:           StringIO.new("fake"),
        filename:     "already.jpg",
        content_type: "image/jpeg"
      )
      # Should return early without touching adapter
      Messaging::DownloadInboundMediaJob.perform_now(@medium.id)
      # Verify it didn't blow up and file is still attached
      assert @medium.reload.file.attached?
    end

    test "skips if provider_media_id blank" do
      @medium.update!(provider_media_id: nil)
      Messaging::DownloadInboundMediaJob.perform_now(@medium.id)
      assert_not @medium.reload.file.attached?
    end

    test "downloads and attaches file when adapter returns valid data" do
      fake_bytes = "FAKEPNG\x89PNG"

      adapter_mock = mock("adapter")
      adapter_mock.expects(:fetch_media).with("meta_123").returns(
        url: "https://example.com/media/123",
        mime_type: "image/jpeg",
        file_size: fake_bytes.bytesize
      )
      adapter_mock.expects(:download_media).with("https://example.com/media/123").returns(fake_bytes)
      MessagingAccount.any_instance.stubs(:adapter).returns(adapter_mock)

      Messaging::DownloadInboundMediaJob.perform_now(@medium.id)

      @medium.reload
      assert @medium.file.attached?
      assert_equal "image/jpeg", @medium.mime_type
      assert_equal fake_bytes.bytesize, @medium.file_size
    end

    test "skips disallowed mime type" do
      adapter_mock = mock("adapter")
      adapter_mock.expects(:fetch_media).with("meta_123").returns(
        url: "https://example.com/media/123",
        mime_type: "application/x-executable",
        file_size: 100
      )
      MessagingAccount.any_instance.stubs(:adapter).returns(adapter_mock)

      Messaging::DownloadInboundMediaJob.perform_now(@medium.id)

      assert_not @medium.reload.file.attached?
    end
  end
end
