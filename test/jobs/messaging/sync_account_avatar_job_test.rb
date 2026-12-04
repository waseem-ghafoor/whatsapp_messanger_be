require "test_helper"

module Messaging
  class SyncAccountAvatarJobTest < ActiveJob::TestCase
    PNG = "\x89PNG\r\n\x1a\n".b + ("\x00" * 64).b
    CDN = "https://scontent.xx.fbcdn.net/v/page.png"

    setup do
      @account = MessagingAccount.create!(
        user: users(:owner), organization: organizations(:owner_org),
        channel: :facebook_messenger, provider: :meta_messenger, name: "My Page",
        status: :connected, external_number_id: "PAGE#{SecureRandom.hex(4)}",
        credentials: { access_token: "tok", page_id: "PAGE1" }.to_json
      )
    end

    def stub_picture(url)
      stub_request(:get, /graph.facebook.com.*PAGE1\?fields=picture/)
        .to_return(status: 200, headers: { "Content-Type" => "application/json" },
                   body: { picture: { data: { url: url } } }.to_json)
    end

    test "copies the Page picture into storage and exposes avatar_url" do
      stub_picture(CDN)
      stub_request(:get, CDN).to_return(status: 200, body: PNG, headers: { "Content-Type" => "image/png" })

      SyncAccountAvatarJob.perform_now(@account.id)

      assert @account.reload.avatar.attached?
      assert_equal "image/png", @account.avatar.content_type
      assert_match %r{/rails/active_storage/blobs/}, Messaging::Accounts::Serializer.call(@account)["avatar_url"]
    end

    test "refuses picture URLs outside Meta's CDNs" do
      stub_picture("https://evil.example.com/x.png")

      SyncAccountAvatarJob.perform_now(@account.id)

      assert_not @account.reload.avatar.attached?
    end

    test "ignores non-image responses" do
      stub_picture(CDN)
      stub_request(:get, CDN).to_return(status: 200, body: "<html></html>")

      SyncAccountAvatarJob.perform_now(@account.id)

      assert_not @account.reload.avatar.attached?
    end

    test "skips accounts that are not connected" do
      @account.update!(status: :error)

      SyncAccountAvatarJob.perform_now(@account.id) # no Graph stub: any request would raise

      assert_not @account.reload.avatar.attached?
    end

    test "serializer returns nil avatar_url without a picture" do
      assert_nil Messaging::Accounts::Serializer.call(@account)["avatar_url"]
    end
  end
end
