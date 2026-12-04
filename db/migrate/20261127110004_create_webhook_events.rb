class CreateWebhookEvents < ActiveRecord::Migration[8.0]
  def change
    create_table :webhook_events, id: :uuid, default: -> { "gen_random_uuid()" } do |t|
      t.uuid   :api_application_id, null: false
      t.string :event_type,         null: false
      t.string :resource_type,      null: false
      t.uuid   :resource_id
      t.jsonb  :payload,            null: false

      t.datetime :created_at, null: false
    end

    add_index :webhook_events, %i[api_application_id created_at],
              order: { created_at: :desc },
              name: "index_webhook_events_on_app_created_at"

    add_foreign_key :webhook_events, :api_applications, on_delete: :cascade
  end
end
