-- ---------------------------------------------------------------
-- Add read.capacitation.local permission to Employee role.
-- This allows employees to view available training courses in their subsidiary.
-- Source of truth: api/docs/RBAC.md.
-- ---------------------------------------------------------------
BEGIN;

-- The permission already exists from migration 012, so we only need to assign it
INSERT INTO RolePermission (role_id, permission_id)
SELECT r.id, p.uniqueId
FROM (VALUES
    ('Employee', 'read.capacitation.local')
) AS v(role_name, permission_name)
JOIN Role r       ON r.name = v.role_name
JOIN Permission p ON p.name = v.permission_name;

COMMIT;
