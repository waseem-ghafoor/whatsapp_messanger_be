class SetOrganizationIdNotNull < ActiveRecord::Migration[8.0]
  # Step 3: enforce NOT NULL now that every row has been backfilled.
  # Also replaces the user-based index on messaging_accounts with an
  # org-based one, and drops redundant user-scoped unique indexes
  # that are superseded by the org-scoped query path.
  def up
    change_column_null :messaging_accounts, :organization_id, false
    change_column_null :api_applications,   :organization_id, false

    add_index :messaging_accounts, [ :organization_id, :channel ], if_not_exists: true
    add_index :api_applications,   :organization_id,               if_not_exists: true
  end

  def down
    change_column_null :messaging_accounts, :organization_id, true
    change_column_null :api_applications,   :organization_id, true

    remove_index :messaging_accounts, [ :organization_id, :channel ],
                 if_exists: true
    remove_index :api_applications, :organization_id,
                 if_exists: true
  end
end
