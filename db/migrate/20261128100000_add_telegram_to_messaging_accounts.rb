class AddTelegramToMessagingAccounts < ActiveRecord::Migration[8.0]
  # The channel and provider columns are plain string enums — no DB-level
  # constraints need to change; Rails validates values in the model layer.
  # This migration is intentionally a no-op at the DB level; it exists as a
  # marker so the schema version advances and future readers can follow the
  # timeline of Telegram support being added.
  def change
  end
end
