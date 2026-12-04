class CreateScheduledMessages < ActiveRecord::Migration[8.0]
  def change
    create_table :scheduled_messages, id: :uuid, default: -> { "gen_random_uuid()" } do |t|
      t.references :conversation, type: :uuid, null: false, foreign_key: true
      t.references :user, type: :uuid, null: false, foreign_key: true
      t.text :body, null: false
      t.datetime :scheduled_at, null: false
      t.datetime :sent_at
      t.string :status, default: "pending", null: false
      t.string :error_message
      t.timestamps
    end

    add_index :scheduled_messages, [ :status, :scheduled_at ]
  end
end
