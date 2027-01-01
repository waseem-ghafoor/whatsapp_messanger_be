class CreateTeams < ActiveRecord::Migration[8.0]
  def change
    create_table :teams, id: :uuid do |t|
      t.references :organization, type: :uuid, null: false, foreign_key: true
      t.string :name, null: false
      t.string :assignment_strategy, null: false, default: "manual"
      t.uuid :last_assigned_user_id
      t.timestamps
    end
    add_index :teams, %i[organization_id name], unique: true

    create_table :team_memberships, id: :uuid do |t|
      t.references :team, type: :uuid, null: false, foreign_key: { on_delete: :cascade }
      t.references :user, type: :uuid, null: false, foreign_key: { on_delete: :cascade }
      t.timestamps
    end
    add_index :team_memberships, %i[team_id user_id], unique: true

    add_reference :conversations, :team, type: :uuid, foreign_key: { on_delete: :nullify }
  end
end
