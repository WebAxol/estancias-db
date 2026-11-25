-- ---------------------------------------------------------------
-- Seed permissions and assign them to roles.
-- Source of truth: api/docs/RBAC.md (sections 4 and 6).
-- Permission names follow <read|write>.<domain>.<local|global>.
-- Each role stores its complete permission set (no inheritance in the
-- database), so the login use case can read them with one query.
-- Role names come from 002-seed-roles.sql. The Null role (id 0)
-- gets no permissions.
-- ---------------------------------------------------------------
INSERT INTO Permission (name) VALUES
    ('write.attendance.local'),
    ('read.attendance.local'),
    ('read.attendance.global'),
    ('write.employee.local'),
    ('write.employee.global'),
    ('read.employee.local'),
    ('read.employee.global'),
    ('write.incident.local'),
    ('read.incident.local'),
    ('read.incident.global'),
    ('write.capacitation.local'),
    ('write.capacitation.global'),
    ('write.employee_capacitation.local');

INSERT INTO RolePermission (role_id, permission_id)
SELECT r.id, p.uniqueId
FROM (VALUES
    -- Employee
    ('Employee',    'write.attendance.local'),
    -- Coordinator
    ('Coordinator', 'write.attendance.local'),
    ('Coordinator', 'read.attendance.local'),
    ('Coordinator', 'read.employee.local'),
    ('Coordinator', 'write.incident.local'),
    ('Coordinator', 'read.incident.local'),
    ('Coordinator', 'write.capacitation.local'),
    ('Coordinator', 'write.employee_capacitation.local'),
    -- Manager (lacks incident registration)
    ('Manager',     'write.attendance.local'),
    ('Manager',     'read.attendance.local'),
    ('Manager',     'write.employee.local'),
    ('Manager',     'read.employee.local'),
    ('Manager',     'read.incident.local'),
    ('Manager',     'write.capacitation.local'),
    ('Manager',     'write.employee_capacitation.local'),
    -- Director (global scope only)
    ('Director',    'read.attendance.global'),
    ('Director',    'write.employee.global'),
    ('Director',    'read.employee.global'),
    ('Director',    'read.incident.global'),
    ('Director',    'write.capacitation.global')
) AS v(role_name, permission_name)
JOIN Role r       ON r.name = v.role_name
JOIN Permission p ON p.name = v.permission_name;
