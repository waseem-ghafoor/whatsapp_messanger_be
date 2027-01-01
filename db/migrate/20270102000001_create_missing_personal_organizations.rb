# Users who signed up after BackfillPersonalOrganizations ran never got an
# organization. Gives one to each user without a membership; users who already
# belong to an organization are left alone.
class CreateMissingPersonalOrganizations < ActiveRecord::Migration[8.0]
  def up
    execute <<~SQL
      DO $$
      DECLARE
        r          RECORD;
        new_org_id UUID;
      BEGIN
        FOR r IN
          SELECT * FROM users u
          WHERE NOT EXISTS (SELECT 1 FROM memberships m WHERE m.user_id = u.id)
        LOOP
          INSERT INTO organizations (id, name, created_at, updated_at)
          VALUES (
            gen_random_uuid(),
            'Personal — ' || COALESCE(NULLIF(TRIM(CONCAT_WS(' ', r.first_name, r.last_name)), ''), r.email),
            NOW(), NOW()
          )
          RETURNING id INTO new_org_id;

          INSERT INTO memberships (id, organization_id, user_id, role, created_at, updated_at)
          VALUES (gen_random_uuid(), new_org_id, r.id, 'owner', NOW(), NOW());
        END LOOP;
      END $$;
    SQL
  end

  # Nothing to undo: the organizations may already hold the users' data.
  def down; end
end
