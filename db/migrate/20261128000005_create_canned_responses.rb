class CreateCannedResponses < ActiveRecord::Migration[8.0]
  def change
    create_table :canned_responses, id: :uuid, default: -> { "gen_random_uuid()" } do |t|
      t.references :organization, type: :uuid, null: false, foreign_key: true
      t.string :shortcut, null: false
      t.string :name, null: false
      t.text :body, null: false
      t.timestamps
    end

    add_index :canned_responses, [ :organization_id, :shortcut ], unique: true
  end
end
