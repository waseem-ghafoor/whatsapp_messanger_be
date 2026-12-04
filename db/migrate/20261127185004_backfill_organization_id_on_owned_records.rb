class BackfillOrganizationIdOnOwnedRecords < ActiveRecord::Migration[8.0]
  # Step 2: set organization_id from the user's personal organization.
  # Each row inherits the organization of the user who created it.
  def up
    execute <<~SQL
      UPDATE messaging_accounts ma
      SET    organization_id = m.organization_id
      FROM   memberships m
      WHERE  m.user_id = ma.user_id
        AND  m.role    = 'owner'
        AND  ma.organization_id IS NULL
    SQL

    execute <<~SQL
      UPDATE api_applications aa
      SET    organization_id = m.organization_id
      FROM   memberships m
      WHERE  m.user_id = aa.user_id
        AND  m.role    = 'owner'
        AND  aa.organization_id IS NULL
    SQL
  end

  def down
    execute "UPDATE messaging_accounts SET organization_id = NULL"
    execute "UPDATE api_applications   SET organization_id = NULL"
  end
end
