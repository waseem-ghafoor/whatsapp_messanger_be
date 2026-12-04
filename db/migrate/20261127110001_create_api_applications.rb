class CreateApiApplications < ActiveRecord::Migration[8.0]
  def change
    create_table :api_applications, id: :uuid, default: -> { "gen_random_uuid()" } do |t|
      t.uuid    :user_id,     null: false
      t.string  :name,        null: false
      t.string  :description
      t.string  :status,      null: false, default: "active"

      t.timestamps
    end

    add_index :api_applications, :user_id
    add_foreign_key :api_applications, :users, on_delete: :cascade
  end
end
