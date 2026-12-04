class AddOrganizationToMessageTemplates < ActiveRecord::Migration[8.0]
  def change
    add_reference :message_templates, :organization, type: :uuid, foreign_key: true unless column_exists?(:message_templates, :organization_id)
    add_column :message_templates, :status, :string, default: "pending" unless column_exists?(:message_templates, :status)
    add_column :message_templates, :category, :string unless column_exists?(:message_templates, :category)
    add_column :message_templates, :components, :jsonb, default: [] unless column_exists?(:message_templates, :components)
    add_column :message_templates, :provider_id, :string unless column_exists?(:message_templates, :provider_id)
  end
end
