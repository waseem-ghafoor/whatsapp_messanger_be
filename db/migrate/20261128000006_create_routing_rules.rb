class CreateRoutingRules < ActiveRecord::Migration[8.0]
  def change
    create_table :routing_rules, id: :uuid, default: -> { "gen_random_uuid()" } do |t|
      t.references :organization, type: :uuid, null: false, foreign_key: true
      t.string :name, null: false
      t.jsonb :conditions, default: []
      t.jsonb :action, default: {}
      t.integer :priority, default: 0, null: false
      t.boolean :active, default: true, null: false
      t.timestamps
    end
  end
end
