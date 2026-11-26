-- ---------------------------------------------------------------
-- RF-02, RF-10, RF-11: personnel type, hire and departure dates, and a history of
-- personnel changes.
--
-- Role (access level) and personnel type (job) are different things. A "lead teacher"
-- and an "assistant" both have the Employee role.
-- Id 0 is the Null object, same convention as 003-seed-null-defaults.sql.
-- ---------------------------------------------------------------
BEGIN;

CREATE TABLE PersonnelType (
    id          INT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    name        VARCHAR(100) NOT NULL UNIQUE,
    description VARCHAR(255)
);

INSERT INTO PersonnelType (id, name, description)
OVERRIDING SYSTEM VALUE
VALUES (0, 'Unspecified', 'Default personnel type when none is assigned');

INSERT INTO PersonnelType (name, description) VALUES
    ('Coordinator',          'Coordinates a room'),
    ('Lead teacher',         'Leads the activities of a room'),
    ('Assistant',            'Assists in a room'),
    ('Kitchen staff',        'Prepares and serves food'),
    ('Cleaning staff',       'Cleans the site'),
    ('Administrative staff', 'Administrative tasks of the site');

ALTER TABLE Employee
    ADD COLUMN personnel_type_id  INT NOT NULL DEFAULT 0 REFERENCES PersonnelType (id),
    ADD COLUMN hired_at           DATE NOT NULL DEFAULT CURRENT_DATE,
    ADD COLUMN terminated_at      DATE,
    ADD COLUMN termination_reason VARCHAR(255),
    ADD CONSTRAINT ck_employee_termination
        CHECK (terminated_at IS NULL OR terminated_at >= hired_at);

-- An employee's room must belong to the employee's subsidiary. Room 0 (Null) is allowed
-- with any subsidiary, because the API stores "no room" as 0.
CREATE FUNCTION check_employee_room() RETURNS TRIGGER AS $$
BEGIN
    IF NEW.room_id IS NOT NULL AND NEW.room_id <> 0 AND NOT EXISTS (
        SELECT 1 FROM Room r
        WHERE r.uniqueId = NEW.room_id AND r.subsidiary_id = NEW.subsidiary_id
    ) THEN
        RAISE EXCEPTION 'room % does not belong to subsidiary %', NEW.room_id, NEW.subsidiary_id
            USING ERRCODE = 'check_violation';
    END IF;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER trg_employee_room
    BEFORE INSERT OR UPDATE OF room_id, subsidiary_id ON Employee
    FOR EACH ROW EXECUTE FUNCTION check_employee_room();

-- Case-insensitive uniqueness: "Ana@x.com" and "ana@x.com" are the same person.
CREATE UNIQUE INDEX ux_employee_email_lower ON Employee (lower(email));

-- ---------------------------------------------------------------
-- Personnel change history. Filled by a trigger, so it is complete no matter which
-- client writes to Employee. The API can name the actor for the transaction with:
--     SET LOCAL app.actor_id = '<employee id>';
-- Without it changed_by stays NULL.
-- ---------------------------------------------------------------
CREATE TYPE employee_change_type AS ENUM
    ('HIRED', 'TRANSFERRED', 'ROLE_CHANGED', 'TERMINATED', 'REINSTATED');

CREATE TABLE EmployeeChange (
    id                 INT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    employee_id        INT NOT NULL REFERENCES Employee (id),
    change_type        employee_change_type NOT NULL,
    from_subsidiary_id INT REFERENCES Subsidiary (uniqueId),
    to_subsidiary_id   INT REFERENCES Subsidiary (uniqueId),
    from_room_id       INT REFERENCES Room (uniqueId),
    to_room_id         INT REFERENCES Room (uniqueId),
    from_role_id       INT REFERENCES Role (id),
    to_role_id         INT REFERENCES Role (id),
    effective_date     DATE NOT NULL,
    changed_by         INT REFERENCES Employee (id),
    changed_at         TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP
);

CREATE FUNCTION track_employee_change() RETURNS TRIGGER AS $$
DECLARE
    actor INT := NULLIF(current_setting('app.actor_id', true), '')::INT;
BEGIN
    IF TG_OP = 'INSERT' THEN
        INSERT INTO EmployeeChange
            (employee_id, change_type, to_subsidiary_id, to_room_id, to_role_id,
             effective_date, changed_by)
        VALUES (NEW.id, 'HIRED', NEW.subsidiary_id, NEW.room_id, NEW.roleId,
                NEW.hired_at, actor);
        RETURN NEW;
    END IF;

    IF NEW.subsidiary_id IS DISTINCT FROM OLD.subsidiary_id
       OR NEW.room_id IS DISTINCT FROM OLD.room_id THEN
        INSERT INTO EmployeeChange
            (employee_id, change_type, from_subsidiary_id, to_subsidiary_id,
             from_room_id, to_room_id, effective_date, changed_by)
        VALUES (NEW.id, 'TRANSFERRED', OLD.subsidiary_id, NEW.subsidiary_id,
                OLD.room_id, NEW.room_id, CURRENT_DATE, actor);
    END IF;

    IF NEW.roleId IS DISTINCT FROM OLD.roleId THEN
        INSERT INTO EmployeeChange
            (employee_id, change_type, from_role_id, to_role_id, effective_date, changed_by)
        VALUES (NEW.id, 'ROLE_CHANGED', OLD.roleId, NEW.roleId, CURRENT_DATE, actor);
    END IF;

    IF OLD.terminated_at IS NULL AND NEW.terminated_at IS NOT NULL THEN
        INSERT INTO EmployeeChange
            (employee_id, change_type, from_subsidiary_id, from_room_id, from_role_id,
             effective_date, changed_by)
        VALUES (NEW.id, 'TERMINATED', NEW.subsidiary_id, NEW.room_id, NEW.roleId,
                NEW.terminated_at, actor);
    ELSIF OLD.terminated_at IS NOT NULL AND NEW.terminated_at IS NULL THEN
        INSERT INTO EmployeeChange
            (employee_id, change_type, to_subsidiary_id, to_room_id, to_role_id,
             effective_date, changed_by)
        VALUES (NEW.id, 'REINSTATED', NEW.subsidiary_id, NEW.room_id, NEW.roleId,
                CURRENT_DATE, actor);
    END IF;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

-- Employees that already exist when this migration runs get a HIRED row. Their real hire
-- date is unknown, so hired_at is the migration date (the column default). Correct it by
-- hand if the real dates are known.
INSERT INTO EmployeeChange
    (employee_id, change_type, to_subsidiary_id, to_room_id, to_role_id, effective_date)
SELECT id, 'HIRED', subsidiary_id, room_id, roleId, hired_at FROM Employee;

CREATE TRIGGER trg_employee_change
    AFTER INSERT OR UPDATE ON Employee
    FOR EACH ROW EXECUTE FUNCTION track_employee_change();

COMMIT;
