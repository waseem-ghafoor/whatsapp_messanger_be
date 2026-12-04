class CreateProviderWebhookEvents < ActiveRecord::Migration[8.0]
  def change
    create_table :provider_webhook_events, id: :uuid, default: -> { "gen_random_uuid()" } do |t|
      t.string   :provider,             null: false
      t.string   :signature
      t.jsonb    :payload,              null: false, default: {}
      t.string   :status,               null: false, default: "pending"
      t.uuid     :messaging_account_id
      t.string   :error_message
      t.datetime :received_at,          null: false
      t.datetime :processed_at

      t.timestamps
    end

    add_index :provider_webhook_events, %i[status received_at]
    add_index :provider_webhook_events, %i[messaging_account_id received_at],
              order: { received_at: :desc },
              name: "index_provider_webhook_events_on_account_received_at"

    add_foreign_key :provider_webhook_events, :messaging_accounts,
                    column: :messaging_account_id, on_delete: :nullify
  end
end
