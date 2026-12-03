-- ---------------------------------------------------------------
-- Coordinator permission overrides. A Manager or Director can deny individual
-- permissions of one Coordinator on top of the role the Coordinator already holds.
-- A Deny_Override never grants a permission the role lacks, so it cannot raise
-- privileges; it only subtracts from the Coordinator role's RolePermission set.
-- Source of truth: api/.kiro/specs/coordinator-permission-overrides/design.md.
-- ---------------------------------------------------------------
BEGIN;

CREATE TABLE EmployeeDeniedPermission (
    id             INT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    employee_id    INT NOT NULL REFERENCES Employee (id) ON DELETE CASCADE,
    permission_id  INT NOT NULL REFERENCES Permission (uniqueId),
    record_meta_id INT NOT NULL UNIQUE REFERENCES RecordMetadata (id),
    UNIQUE (employee_id, permission_id)
);

-- Keeps the invariant "a Deny_Override only exists for a Coordinator, for a
-- permission the Coordinator role actually grants, and never for the
-- Non_Deniable_Permission" true no matter which code path writes the row.
CREATE FUNCTION check_employee_denied_permission() RETURNS TRIGGER AS $$
DECLARE
    emp_role_id    INT;
    coordinator_id INT := (SELECT id FROM Role WHERE name = 'Coordinator');
    perm_name      TEXT;
BEGIN
    SELECT roleId INTO emp_role_id FROM Employee WHERE id = NEW.employee_id;

    IF emp_role_id IS DISTINCT FROM coordinator_id THEN
        RAISE EXCEPTION 'employee % is not a Coordinator', NEW.employee_id
            USING ERRCODE = 'check_violation';
    END IF;

    SELECT name INTO perm_name FROM Permission WHERE uniqueId = NEW.permission_id;

    IF perm_name = 'write.attendance.local' THEN
        RAISE EXCEPTION 'permission write.attendance.local cannot be denied'
            USING ERRCODE = 'check_violation';
    END IF;

    IF NOT EXISTS (
        SELECT 1 FROM RolePermission rp
        WHERE rp.role_id = coordinator_id AND rp.permission_id = NEW.permission_id
    ) THEN
        RAISE EXCEPTION 'permission % is not in the Coordinator role permissions', NEW.permission_id
            USING ERRCODE = 'check_violation';
    END IF;

    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER trg_employee_denied_permission_check
    BEFORE INSERT OR UPDATE OF employee_id, permission_id ON EmployeeDeniedPermission
    FOR EACH ROW EXECUTE FUNCTION check_employee_denied_permission();

-- When a Coordinator's role changes to anything else, their denies no longer apply to
-- any role's RolePermission set, so they are removed in the same transaction as the
-- role change, regardless of which code path updates Employee.roleId.
CREATE FUNCTION remove_denied_permissions_on_role_change() RETURNS TRIGGER AS $$
BEGIN
    IF NEW.roleId IS DISTINCT FROM OLD.roleId
       AND OLD.roleId = (SELECT id FROM Role WHERE name = 'Coordinator') THEN
        DELETE FROM EmployeeDeniedPermission WHERE employee_id = NEW.id;
    END IF;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER trg_employee_denied_permission_role_change
    AFTER UPDATE OF roleId ON Employee
    FOR EACH ROW EXECUTE FUNCTION remove_denied_permissions_on_role_change();

COMMIT;

-- ALTER TYPE ... ADD VALUE must run outside the transaction block that creates the
-- table and triggers above, to avoid any version ambiguity around using a new enum
-- value in the same transaction that added it.
BEGIN;

ALTER TYPE employee_change_type ADD VALUE 'PERMISSIONS_OVERRIDDEN';

COMMIT;

-- New unscoped permissions that gate the override feature. They carry no scope on
-- purpose: the scope of every request still comes from the existing
-- read.employee.*/write.employee.* permissions.
BEGIN;

INSERT INTO Permission (name) VALUES
    ('read.employee_permission'),
    ('write.employee_permission');

INSERT INTO RolePermission (role_id, permission_id)
SELECT r.id, p.uniqueId
FROM (VALUES
    ('Manager',  'read.employee_permission'),
    ('Manager',  'write.employee_permission'),
    ('Director', 'read.employee_permission'),
    ('Director', 'write.employee_permission')
) AS v(role_name, permission_name)
JOIN Role r       ON r.name = v.role_name
JOIN Permission p ON p.name = v.permission_name;

COMMIT;
