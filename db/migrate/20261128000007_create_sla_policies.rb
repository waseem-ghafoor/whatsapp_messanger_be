class CreateSlaPolicies < ActiveRecord::Migration[8.0]
  def change
    create_table :sla_policies, id: :uuid, default: -> { "gen_random_uuid()" } do |t|
      t.references :organization, type: :uuid, null: false, foreign_key: true
      t.string :name, null: false
      t.integer :first_response_minutes, null: false
      t.integer :resolution_minutes
      t.boolean :active, default: true, null: false
      t.timestamps
    end

    add_reference :conversations, :sla_policy, type: :uuid, foreign_key: true
    add_column :conversations, :first_response_at, :datetime
    add_column :conversations, :sla_breach_at, :datetime
  end
end
