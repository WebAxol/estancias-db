-- ---------------------------------------------------------------
-- Permissions for reports, coordinator overview and ARCO requests, and the
-- LoginAttempt table used by login throttling. Source of truth: api/docs/RBAC.md.
-- ---------------------------------------------------------------
BEGIN;

INSERT INTO Permission (name) VALUES
    ('read.report.local'),
    ('read.report.global'),
    ('read.coordinator.local'),
    ('read.coordinator.global'),
    ('read.arco_request.global'),
    ('write.arco_request.global');

INSERT INTO RolePermission (role_id, permission_id)
SELECT r.id, p.uniqueId
FROM (VALUES
    ('Manager',  'read.report.local'),
    ('Manager',  'read.coordinator.local'),
    ('Director', 'read.report.global'),
    ('Director', 'read.coordinator.global'),
    ('Director', 'read.arco_request.global'),
    ('Director', 'write.arco_request.global')
) AS v(role_name, permission_name)
JOIN Role r       ON r.name = v.role_name
JOIN Permission p ON p.name = v.permission_name;

CREATE TABLE LoginAttempt (
    id           BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    email        VARCHAR(255) NOT NULL,
    attempted_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    succeeded    BOOLEAN NOT NULL
);
CREATE INDEX ix_login_attempt_email ON LoginAttempt (lower(email), attempted_at);

-- Unique permission names, so a repeated seed fails instead of duplicating.
ALTER TABLE Permission ADD CONSTRAINT uq_permission_name UNIQUE (name);

COMMIT;
