require "test_helper"

class MessagingAccountTest < ActiveSupport::TestCase
  setup do
    @account = messaging_accounts(:owner_account)
  end

  test "sendable? requires connected status and credentials" do
    assert @account.sendable?

    @account.status = "disconnected"
    refute @account.sendable?

    @account.status = "connected"
    @account.credentials = nil
    refute @account.sendable?
  end

  test "as_json does not expose credentials" do
    json = @account.as_json
    refute json.key?("credentials"), "credentials must not appear in as_json"
  end

  test "for_owner scope returns only owner accounts" do
    owner_org    = organizations(:owner_org)
    intruder_org = organizations(:intruder_org)

    owner_accounts    = MessagingAccount.for_owner(owner_org)
    intruder_accounts = MessagingAccount.for_owner(intruder_org)

    assert_includes owner_accounts, messaging_accounts(:owner_account)
    assert_not_includes owner_accounts, messaging_accounts(:intruder_account)
    assert_not_includes intruder_accounts, messaging_accounts(:owner_account)
  end

  test "unique constraint on (provider, external_number_id)" do
    duplicate = MessagingAccount.new(
      user: users(:intruder),
      organization: organizations(:intruder_org),
      channel: "whatsapp",
      provider: "meta_whatsapp",
      name: "Dupe",
      external_number_id: @account.external_number_id,
      credentials: "x",
      status: "pending",
      webhook_status: "unverified"
    )
    assert_raises(ActiveRecord::RecordNotUnique) { duplicate.save!(validate: false) }
  end

  test "status enum values are strings" do
    assert_equal "connected", @account.status
  end

  # WA-001 acceptance criterion: "A model declaring `encrypts :secret` round-trips,
  # and the value read straight out of Postgres is ciphertext."
  #
  # These build the record in-test rather than using messaging_accounts.yml: the
  # fixtures hold plain text, and config.active_record.encryption.support_unencrypted_data
  # is true in test, so a fixture-based assertion would pass even with encryption off.
  SECRET_CREDENTIALS = '{"access_token":"EAAG-plaintext-secret-token"}'

  test "credentials round-trip through Active Record Encryption" do
    account = create_encrypted_account

    assert_equal SECRET_CREDENTIALS, account.reload.credentials
    assert_equal SECRET_CREDENTIALS, MessagingAccount.find(account.id).credentials
  end

  test "credentials are stored in Postgres as ciphertext" do
    account = create_encrypted_account
    raw     = raw_credentials_column(account)

    assert_not_nil raw, "no row found for the account under test"
    assert_not_equal SECRET_CREDENTIALS, raw, "credentials column holds plain text"
    assert_not_includes raw, "EAAG-plaintext-secret-token"

    envelope = JSON.parse(raw)
    assert envelope.key?("p"), "expected an Active Record Encryption envelope, got: #{raw}"
  end

  private
    def create_encrypted_account
      MessagingAccount.create!(
        user: users(:owner),
        organization: organizations(:owner_org),
        channel: "whatsapp",
        provider: "meta_whatsapp",
        name: "Encryption round-trip",
        external_number_id: "999999999999999",
        credentials: SECRET_CREDENTIALS,
        status: "pending",
        webhook_status: "unverified"
      )
    end

    # Deliberately bypasses the attribute layer: pluck/pick would decrypt.
    def raw_credentials_column(account)
      connection = MessagingAccount.connection
      connection.select_value(
        "SELECT credentials FROM messaging_accounts WHERE id = #{connection.quote(account.id)}"
      )
    end
end
