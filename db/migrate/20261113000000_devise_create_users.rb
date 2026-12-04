class DeviseCreateUsers < ActiveRecord::Migration[8.0]
  def change
    enable_extension "pgcrypto"

    create_table :users, id: :uuid do |t|
      ## Required by devise_token_auth
      t.string :provider, null: false, default: "email"
      t.string :uid, null: false, default: ""

      ## Database authenticatable
      t.string :email,              null: false, default: ""
      t.string :encrypted_password, null: false, default: ""

      ## Recoverable (+ resend limits, see PasswordResetsController)
      t.string   :reset_password_token
      t.datetime :reset_password_sent_at
      t.integer  :reset_password_send_count, null: false, default: 0
      t.datetime :reset_password_cycle_started_at

      ## Rememberable
      t.datetime :remember_created_at

      ## Confirmable (+ resend limit, see EmailConfirmationsController)
      t.string   :confirmation_token
      t.datetime :confirmed_at
      t.datetime :confirmation_sent_at
      t.integer  :confirmation_resend_count, null: false, default: 0

      ## Profile
      t.string :first_name, null: false
      t.string :last_name
      t.string :phone

      ## Tokens (for devise_token_auth)
      t.json :tokens

      t.timestamps null: false
    end

    add_index :users, [ :uid, :provider ], unique: true
    add_index :users, :email,                unique: true
    add_index :users, :reset_password_token, unique: true
    add_index :users, :confirmation_token,   unique: true
  end
end
