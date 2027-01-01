class AddTemplateToBroadcasts < ActiveRecord::Migration[8.0]
  def change
    add_reference :broadcasts, :message_template, type: :uuid, foreign_key: true, null: true
  end
end
