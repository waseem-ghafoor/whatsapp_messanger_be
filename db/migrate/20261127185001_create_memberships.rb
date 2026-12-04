class CreateMemberships < ActiveRecord::Migration[8.0]
  def change
    create_table :memberships, id: :uuid, default: -> { "gen_random_uuid()" } do |t|
      t.references :organization, null: false, foreign_key: { on_delete: :cascade }, type: :uuid
      t.references :user,         null: false, foreign_key: { on_delete: :cascade }, type: :uuid
      t.string     :role,         null: false, default: "member"
      t.timestamps
    end

    add_index :memberships, [ :organization_id, :user_id ], unique: true
  end
end
