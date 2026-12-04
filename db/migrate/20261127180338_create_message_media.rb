class CreateMessageMedia < ActiveRecord::Migration[8.0]
  def change
    create_table :message_media, id: :uuid, default: -> { "gen_random_uuid()" } do |t|
      t.references :message, null: false, foreign_key: { on_delete: :cascade }, type: :uuid,
                             index: { unique: true, name: "index_message_media_on_message_id" }
      t.string  :provider_media_id
      t.string  :mime_type
      t.bigint  :file_size
      t.string  :filename
      t.text    :caption
      t.string  :url
      t.timestamps
    end

  end
end
