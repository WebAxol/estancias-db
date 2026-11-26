-- ---------------------------------------------------------------
-- New permissions for RF-12, RF-13 and RF-15. Source of truth: api/docs/RBAC.md.
--
-- Employees see their own courses and every user sees role aliases with only a valid
-- token, so those two have no permission (same as "consult own schedule" in RBAC.md).
-- ---------------------------------------------------------------
BEGIN;

INSERT INTO Permission (name) VALUES
    ('read.capacitation.local'),
    ('read.capacitation.global'),
    ('read.employee_capacitation.local'),
    ('read.employee_capacitation.global'),
    ('write.role_alias.local');

INSERT INTO RolePermission (role_id, permission_id)
SELECT r.id, p.uniqueId
FROM (VALUES
    ('Coordinator', 'read.capacitation.local'),
    ('Coordinator', 'read.employee_capacitation.local'),
    ('Manager',     'read.capacitation.local'),
    ('Manager',     'read.employee_capacitation.local'),
    ('Manager',     'write.role_alias.local'),
    ('Director',    'read.capacitation.global'),
    ('Director',    'read.employee_capacitation.global')
) AS v(role_name, permission_name)
JOIN Role r       ON r.name = v.role_name
JOIN Permission p ON p.name = v.permission_name;

COMMIT;
