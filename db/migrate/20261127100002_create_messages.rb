class CreateMessages < ActiveRecord::Migration[8.0]
  def change
    create_table :messages, id: :uuid, default: -> { "gen_random_uuid()" } do |t|
      t.references :conversation,       null: false, foreign_key: { on_delete: :cascade }, type: :uuid
      t.references :messaging_account,  null: false, foreign_key: { on_delete: :cascade }, type: :uuid
      t.string  :provider,              null: false
      t.string  :external_id
      t.string  :direction,             null: false
      t.string  :message_type,          null: false, default: "text"
      t.string  :status,                null: false, default: "pending"
      t.string  :from_phone_number
      t.string  :to_phone_number
      t.text    :body
      t.jsonb   :payload,               null: false, default: {}
      t.string  :error_code
      t.string  :error_message
      t.datetime :sent_at
      t.datetime :delivered_at
      t.datetime :read_at
      t.datetime :failed_at
      t.timestamps
    end

    add_index :messages, [ :provider, :external_id ],
              unique: true,
              where: "external_id IS NOT NULL",
              name: "index_messages_on_provider_external_id"
    add_index :messages, [ :conversation_id, :created_at ]
    add_index :messages, [ :messaging_account_id, :status ]
    add_index :messages, [ :messaging_account_id, :created_at ],
              order: { created_at: :desc },
              name: "index_messages_on_account_created_at_desc"
  end
end
