class CreateApiWebhooks < ActiveRecord::Migration[8.0]
  def change
    create_table :api_webhooks, id: :uuid, default: -> { "gen_random_uuid()" } do |t|
      t.uuid    :api_application_id,    null: false
      t.string  :url,                   null: false
      t.text    :secret,                null: false   # encrypted at rest
      t.jsonb   :events,                null: false, default: []
      t.string  :status,                null: false, default: "active"
      t.string  :description
      t.datetime :last_delivery_at
      t.datetime :last_success_at
      t.datetime :last_failure_at
      t.integer  :consecutive_failures, null: false, default: 0

      t.timestamps
    end

    add_index :api_webhooks, :api_application_id
    add_foreign_key :api_webhooks, :api_applications, on_delete: :cascade
  end
end
