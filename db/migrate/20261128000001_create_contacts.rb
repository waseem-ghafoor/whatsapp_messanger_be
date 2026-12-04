class CreateContacts < ActiveRecord::Migration[8.0]
  def change
    create_table :contacts, id: :uuid, default: -> { "gen_random_uuid()" } do |t|
      t.references :organization, type: :uuid, null: false, foreign_key: true
      t.string :phone_number, null: false
      t.string :name
      t.string :email
      t.text :notes
      t.jsonb :custom_fields, default: {}
      t.string :tags, array: true, default: []
      t.boolean :opted_in, default: true, null: false
      t.datetime :opted_out_at
      t.timestamps
    end

    add_index :contacts, [ :organization_id, :phone_number ], unique: true
    add_index :contacts, :tags, using: :gin
  end
end
