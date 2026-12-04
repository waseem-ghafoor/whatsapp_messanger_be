class CreateLabels < ActiveRecord::Migration[8.0]
  def change
    create_table :labels, id: :uuid, default: -> { "gen_random_uuid()" } do |t|
      t.references :organization, type: :uuid, null: false, foreign_key: true
      t.string :name, null: false
      t.string :color, default: "#6C63FF"
      t.string :description
      t.timestamps
    end

    add_index :labels, [ :organization_id, :name ], unique: true

    create_table :labelings, id: :uuid, default: -> { "gen_random_uuid()" } do |t|
      t.references :label, type: :uuid, null: false, foreign_key: true
      t.string :labelable_type, null: false
      t.uuid :labelable_id, null: false
      t.timestamps
    end

    add_index :labelings, [ :label_id, :labelable_type, :labelable_id ], unique: true, name: "index_labelings_uniqueness"
    add_index :labelings, [ :labelable_type, :labelable_id ], name: "index_labelings_on_labelable"
  end
end
