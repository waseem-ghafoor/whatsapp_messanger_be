class AddOrganizationIdToOwnedTables < ActiveRecord::Migration[8.0]
  # Step 1: add nullable organization_id columns so reads and writes continue
  # uninterrupted while the data migration runs (step 2).
  def change
    add_reference :messaging_accounts, :organization, type: :uuid, null: true,
                  foreign_key: { on_delete: :restrict }
    add_reference :api_applications,   :organization, type: :uuid, null: true,
                  foreign_key: { on_delete: :restrict }
  end
end
