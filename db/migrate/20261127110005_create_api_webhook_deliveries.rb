class CreateApiWebhookDeliveries < ActiveRecord::Migration[8.0]
  def change
    create_table :api_webhook_deliveries, id: :uuid, default: -> { "gen_random_uuid()" } do |t|
      t.uuid    :webhook_event_id, null: false
      t.uuid    :api_webhook_id,   null: false
      t.string  :status,           null: false, default: "pending"
      t.integer :attempts,         null: false, default: 0
      t.integer :response_status
      t.string  :response_body     # truncated to 1 kB
      t.string  :error_message
      t.datetime :last_attempt_at
      t.datetime :next_retry_at
      t.datetime :delivered_at
      t.datetime :failed_at

      t.timestamps
    end

    add_index :api_webhook_deliveries, :webhook_event_id
    add_index :api_webhook_deliveries, %i[api_webhook_id created_at],
              order: { created_at: :desc },
              name: "index_api_webhook_deliveries_on_webhook_created_at"
    add_index :api_webhook_deliveries, %i[status next_retry_at],
              name: "index_api_webhook_deliveries_on_status_next_retry_at"

    add_foreign_key :api_webhook_deliveries, :webhook_events, on_delete: :cascade
    add_foreign_key :api_webhook_deliveries, :api_webhooks,   on_delete: :cascade
  end
end
