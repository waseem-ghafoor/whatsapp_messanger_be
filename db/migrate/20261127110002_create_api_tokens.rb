class CreateApiTokens < ActiveRecord::Migration[8.0]
  def change
    create_table :api_tokens, id: :uuid, default: -> { "gen_random_uuid()" } do |t|
      t.uuid     :api_application_id, null: false
      t.string   :name
      t.string   :token_digest,       null: false
      t.string   :token_prefix,       null: false
      t.jsonb    :scopes,             null: false, default: []
      t.datetime :last_used_at
      t.datetime :expires_at
      t.datetime :revoked_at

      t.timestamps
    end

    add_index :api_tokens, :token_digest, unique: true
    add_index :api_tokens, :api_application_id
    add_foreign_key :api_tokens, :api_applications, on_delete: :cascade
  end
end
