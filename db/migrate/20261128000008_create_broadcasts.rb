class CreateBroadcasts < ActiveRecord::Migration[8.0]
  def change
    create_table :broadcasts, id: :uuid, default: -> { "gen_random_uuid()" } do |t|
      t.references :organization, type: :uuid, null: false, foreign_key: true
      t.references :user, type: :uuid, null: false, foreign_key: true
      t.references :messaging_account, type: :uuid, null: false, foreign_key: true
      t.string :name, null: false
      t.string :status, default: "draft", null: false
      t.datetime :scheduled_at
      t.datetime :started_at
      t.datetime :completed_at
      t.jsonb :template_params, default: {}
      t.integer :total_recipients, default: 0, null: false
      t.integer :sent_count, default: 0, null: false
      t.integer :failed_count, default: 0, null: false
      t.timestamps
    end

    create_table :broadcast_recipients, id: :uuid, default: -> { "gen_random_uuid()" } do |t|
      t.references :broadcast, type: :uuid, null: false, foreign_key: true
      t.references :contact, type: :uuid, null: false, foreign_key: true
      t.string :status, default: "pending", null: false
      t.references :message, type: :uuid, foreign_key: true
      t.string :error_message
      t.timestamps
    end

    add_index :broadcast_recipients, [ :broadcast_id, :contact_id ], unique: true
  end
end
