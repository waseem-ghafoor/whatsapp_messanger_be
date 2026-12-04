class CreateMessageTemplates < ActiveRecord::Migration[8.0]
  def change
    create_table :message_templates, id: :uuid, default: -> { "gen_random_uuid()" } do |t|
      t.references :messaging_account, null: false, foreign_key: { on_delete: :cascade }, type: :uuid
      t.string :name,        null: false
      t.string :language,    null: false
      t.string :category
      t.string :waba_status
      t.jsonb  :components, null: false, default: []
      t.timestamps
    end

    add_index :message_templates, [ :messaging_account_id, :name, :language ],
              unique: true,
              name: "index_message_templates_on_account_name_language"
  end
end
