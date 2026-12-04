require "test_helper"

class Messaging::FetchContactProfileJobTest < ActiveJob::TestCase
  class FakeAdapter < Messaging::Providers::BaseAdapter
    cattr_accessor :result, :calls
    def fetch_contact_profile(psid)
      self.class.calls << psid
      raise result if result.is_a?(Exception)
      result
    end
  end

  setup do
    @original = Messaging::Registry.providers["meta_messenger"]
    Messaging::Registry.register(:meta_messenger, FakeAdapter)
    FakeAdapter.calls  = []
    FakeAdapter.result = { name: "Jane Doe", avatar_url: "https://cdn.example/jane.jpg" }

    owner = users(:owner)
    @account = MessagingAccount.create!(
      user: owner, organization_id: messaging_accounts(:owner_account).organization_id,
      channel: "facebook_messenger", provider: "meta_messenger",
      name: "Page", external_number_id: "999000111", status: :connected
    )
    @conv = Conversation.create!(messaging_account: @account, contact_phone_number: "29602810839315")
  end

  teardown { Messaging::Registry.register(:meta_messenger, @original) }

  test "stores the contact name and avatar" do
    Messaging::FetchContactProfileJob.perform_now(@conv.id)
    @conv.reload
    assert_equal [ "29602810839315" ], FakeAdapter.calls
    assert_equal "Jane Doe", @conv.contact_name
    assert_equal "https://cdn.example/jane.jpg", @conv.contact_avatar_url
    refute @conv.contact_profile_stale?
  end

  test "does not refetch a fresh profile" do
    Messaging::FetchContactProfileJob.perform_now(@conv.id)
    Messaging::FetchContactProfileJob.perform_now(@conv.id)
    assert_equal 1, FakeAdapter.calls.size
  end

  test "force refetches a fresh profile" do
    Messaging::FetchContactProfileJob.perform_now(@conv.id)
    FakeAdapter.result = { name: "Jane Doe", avatar_url: "https://cdn.example/jane-new.jpg" }
    Messaging::FetchContactProfileJob.perform_now(@conv.id, force: true)
    assert_equal 2, FakeAdapter.calls.size
    assert_equal "https://cdn.example/jane-new.jpg", @conv.reload.contact_avatar_url
  end

  test "force does nothing on a channel without profile lookups" do
    @account.update_columns(provider: "meta_whatsapp")
    Messaging::FetchContactProfileJob.perform_now(@conv.id, force: true)
    assert_empty FakeAdapter.calls
  end

  test "refetches once the avatar link may have expired" do
    Messaging::FetchContactProfileJob.perform_now(@conv.id)
    travel 25.hours do
      assert @conv.reload.contact_profile_stale?
      Messaging::FetchContactProfileJob.perform_now(@conv.id)
    end
    assert_equal 2, FakeAdapter.calls.size
  end

  test "a permission error is recorded, not retried on every message" do
    FakeAdapter.result = Messaging::PermanentError.new("(#10) Requires Business Asset User Profile Access")
    Messaging::FetchContactProfileJob.perform_now(@conv.id)
    @conv.reload
    assert_nil @conv.contact_avatar_url
    refute @conv.contact_profile_stale?
  end

  test "whatsapp conversations never need a lookup" do
    refute conversations(:owner_conversation).contact_profile_stale?
  end
end
