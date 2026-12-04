class CreateInternalNotes < ActiveRecord::Migration[8.0]
  def change
    create_table :internal_notes, id: :uuid, default: -> { "gen_random_uuid()" } do |t|
      t.references :conversation, type: :uuid, null: false, foreign_key: true
      t.references :user, type: :uuid, null: false, foreign_key: true
      t.text :body, null: false
      t.timestamps
    end
  end
end
