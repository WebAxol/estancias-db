-- ---------------------------------------------------------------
-- Add write.incident.local permission to the Manager (Encargado, role id 3).
-- The Manager already holds read.incident.local (migration 004), so after
-- this migration it can both register and consult incidents of its subsidiary.
-- The permission already exists from migration 004; only the assignment is new.
-- Source of truth: api/docs/RBAC.md.
-- ---------------------------------------------------------------
BEGIN;

INSERT INTO RolePermission (role_id, permission_id)
SELECT r.id, p.uniqueId
FROM (VALUES
    ('Manager', 'write.incident.local')
) AS v(role_name, permission_name)
JOIN Role r       ON r.name = v.role_name
JOIN Permission p ON p.name = v.permission_name;

COMMIT;
