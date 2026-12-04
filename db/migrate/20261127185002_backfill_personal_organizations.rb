class BackfillPersonalOrganizations < ActiveRecord::Migration[8.0]
  # No-downtime path: runs after organizations + memberships tables exist,
  # before organization_id is added to owned tables.
  # Creates exactly one personal Organization per existing User and links them
  # as owner. Safe to re-run: ON CONFLICT prevents duplicate memberships.
  def up
    execute <<~SQL
      DO $$
      DECLARE
        r          RECORD;
        new_org_id UUID;
      BEGIN
        FOR r IN SELECT * FROM users LOOP
          INSERT INTO organizations (id, name, created_at, updated_at)
          VALUES (
            gen_random_uuid(),
            'Personal — ' || COALESCE(
              NULLIF(TRIM(r.first_name || ' ' || r.last_name), ''),
              r.email
            ),
            NOW(), NOW()
          )
          RETURNING id INTO new_org_id;

          INSERT INTO memberships (id, organization_id, user_id, role, created_at, updated_at)
          VALUES (gen_random_uuid(), new_org_id, r.id, 'owner', NOW(), NOW())
          ON CONFLICT (organization_id, user_id) DO NOTHING;
        END LOOP;
      END $$;
    SQL
  end

  def down
    execute "DELETE FROM memberships"
    execute "DELETE FROM organizations WHERE name LIKE 'Personal — %'"
  end
end
