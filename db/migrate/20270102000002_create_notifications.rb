class CreateNotifications < ActiveRecord::Migration[8.0]
  def change
    create_table :notifications, id: :uuid do |t|
      t.references :organization, type: :uuid, null: false, foreign_key: { on_delete: :cascade }
      t.references :user,         type: :uuid, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.references :conversation, type: :uuid, null: false, foreign_key: { on_delete: :cascade }
      t.references :message,      type: :uuid, null: false, foreign_key: { on_delete: :cascade }
      t.string   :kind, null: false, default: "message_received"
      t.datetime :read_at
      t.timestamps
    end

    # One per user per message, even if the webhook is delivered twice.
    add_index :notifications, %i[user_id message_id], unique: true
    add_index :notifications, %i[user_id organization_id created_at]
    add_index :notifications, %i[user_id organization_id], where: "read_at IS NULL",
                                                           name: "index_notifications_unread"
  end
end
