class AddCrmFieldsToConversations < ActiveRecord::Migration[8.0]
  def change
    add_reference :conversations, :contact, type: :uuid, foreign_key: true
    add_reference :conversations, :assigned_user, type: :uuid, foreign_key: { to_table: :users }
    add_column :conversations, :resolved_at, :datetime
    add_column :conversations, :snoozed_until, :datetime
    add_column :conversations, :priority, :string, default: "normal"
  end
end
