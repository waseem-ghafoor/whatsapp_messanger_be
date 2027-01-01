class CreateConversationStatusEvents < ActiveRecord::Migration[8.0]
  def change
    create_table :conversation_status_events, id: :uuid do |t|
      t.references :conversation, type: :uuid, null: false, foreign_key: true
      t.references :user, type: :uuid, null: true, foreign_key: true
      t.string :from_status
      t.string :to_status, null: false
      t.string :reason
      t.datetime :snoozed_until
      t.timestamps
    end
    add_index :conversation_status_events, %i[conversation_id created_at]
    add_index :conversations, :snoozed_until, where: "status = 'snoozed'", name: "index_conversations_on_snoozed_until_snoozed"
  end
end
