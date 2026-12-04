class CreateMessagingAccounts < ActiveRecord::Migration[8.0]
  def change
    create_table :messaging_accounts, id: :uuid, default: -> { "gen_random_uuid()" } do |t|
      t.references :user, null: false, foreign_key: { on_delete: :restrict }, type: :uuid
      t.string  :channel,              null: false, default: "whatsapp"
      t.string  :provider,             null: false
      t.string  :name,                 null: false
      t.string  :phone_number
      t.string  :display_name
      t.string  :external_number_id
      t.string  :external_account_id
      t.string  :external_app_id
      t.text    :credentials
      t.string  :status,               null: false, default: "pending"
      t.string  :webhook_status,       null: false, default: "unverified"
      t.datetime :token_expires_at
      t.datetime :connection_checked_at
      t.string  :last_error
      t.jsonb   :settings,             null: false, default: {}
      t.timestamps
    end

    add_index :messaging_accounts, [ :user_id, :channel ]
    add_index :messaging_accounts, [ :provider, :external_number_id ],
              unique: true,
              where: "external_number_id IS NOT NULL",
              name: "index_messaging_accounts_on_provider_external_number_id"
    add_index :messaging_accounts, [ :user_id, :provider, :phone_number ],
              unique: true,
              where: "phone_number IS NOT NULL",
              name: "index_messaging_accounts_on_user_provider_phone"
  end
end
