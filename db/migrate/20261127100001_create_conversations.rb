class CreateConversations < ActiveRecord::Migration[8.0]
  def change
    create_table :conversations, id: :uuid, default: -> { "gen_random_uuid()" } do |t|
      t.references :messaging_account, null: false, foreign_key: { on_delete: :cascade }, type: :uuid
      t.string  :contact_phone_number, null: false
      t.string  :contact_name
      t.string  :status,               null: false, default: "open"
      t.datetime :last_message_at
      t.datetime :last_inbound_at
      t.integer :unread_count,         null: false, default: 0
      t.jsonb   :metadata,             null: false, default: {}
      t.timestamps
    end

    add_index :conversations, [ :messaging_account_id, :contact_phone_number ],
              unique: true,
              name: "index_conversations_on_account_and_contact"
    add_index :conversations, [ :messaging_account_id, :last_message_at ],
              order: { last_message_at: :desc },
              name: "index_conversations_on_account_last_message"
  end
end
