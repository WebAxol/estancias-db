-- ---------------------------------------------------------------
-- RF-12, RF-13: training courses.
--
-- Capacitation gets:
--   subsidiary_id the site the course belongs to (RBAC: courses are created per site).
--                 Filled from the creator when omitted. Subsidiary 0 (Null) means a
--                 course for the whole Foundation, created by a Director.
--   starts_at, due_at  course dates and deadline (acceptance criteria of RF-12).
-- EmployeeCapacitation gets:
--   due_at        optional deadline for this employee. NULL means use the course's.
-- Rules:
--   * is_pending and accreditedAt must agree.
--   * An employee cannot hold the same course twice while it is pending. A completed
--     course may be assigned again (recertification after expiresAt).
-- ---------------------------------------------------------------
BEGIN;

ALTER TABLE Capacitation
    ADD COLUMN subsidiary_id INT REFERENCES Subsidiary (uniqueId),
    ADD COLUMN starts_at     DATE,
    ADD COLUMN due_at        DATE,
    ADD CONSTRAINT ck_capacitation_dates
        CHECK (starts_at IS NULL OR due_at IS NULL OR due_at >= starts_at);

UPDATE Capacitation c
SET subsidiary_id = e.subsidiary_id
FROM RecordMetadata m
JOIN Employee e ON e.id = m.created_by
WHERE m.id = c.record_meta_id;

ALTER TABLE Capacitation ALTER COLUMN subsidiary_id SET NOT NULL;

CREATE TRIGGER trg_capacitation_subsidiary
    BEFORE INSERT ON Capacitation
    FOR EACH ROW EXECUTE FUNCTION fill_subsidiary_from_creator();

ALTER TABLE EmployeeCapacitation
    ADD COLUMN due_at DATE,
    ADD CONSTRAINT ck_employee_capacitation_state CHECK (
        (is_pending AND accreditedAt IS NULL)
        OR (NOT is_pending AND accreditedAt IS NOT NULL)
    );

CREATE UNIQUE INDEX ux_employee_capacitation_pending
    ON EmployeeCapacitation (employeeId, capacitationId) WHERE is_pending;

COMMIT;
