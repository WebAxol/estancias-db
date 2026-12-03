-- ---------------------------------------------------------------
-- DEVELOPMENT SEED DATA. NEVER RUN THIS IN PRODUCTION.
--
-- Attendance history for the three months before 2026-12-02 (2026-09-02 to 2026-12-02).
-- Not a migration. Apply it by hand after dev-seed.sql:
--   docker compose exec -T db psql -U estancias_user -d estancias < seeds/attendance-seed.sql
--
-- Safe to run more than once: an employee that already has any record on a work
-- day is skipped for that day. The data is deterministic (md5 based, no random()).
--
-- Who gets records:
--   Employees, Coordinators and Managers that have a schedule. Directors are left out:
--   they belong to the Null subsidiary and their role has no write.attendance.local,
--   so the API could never register their attendance.
--
-- Which days:
--   Only the weekdays in the employee's ScheduleDay, in the subsidiary's time zone.
--   Skipped: Mexican holidays in the window (2026-09-16, 2026-11-16), days before
--   hired_at, days after terminated_at, and any moment later than now.
--
-- What each day looks like (same rules the API enforces):
--   ~83% ON_TIME   arrival from 20 min before the shift to 10 min after (the grace period)
--   ~12% LATE      arrival 11 to 50 min after the shift start, with a reason
--   ~5%  ABSENT    marked 30 min after the shift start, with a reason, and no exit
--   ON_TIME and LATE get one EXITED entry, after the arrival, near the shift end.
--   Today an afternoon shift may still be open (arrival without exit) if its exit time
--   has not happened yet.
--   created_by: the room's Coordinator for an Employee, the site's Manager for a
--   Coordinator, the person themselves for a Manager (or when nobody else exists).
--
-- Side effect on employees: dev-seed.sql gives every seeded employee hired_at = the day
-- the seed ran. Attendance before the hire date would be invalid, so seeded employees
-- hired after 2026-09-01 get a deterministic earlier hired_at (March to August 2026) and
-- their HIRED row in EmployeeChange is updated to match.
--
-- All checks at the end abort and roll back the whole script when they fail.
-- ---------------------------------------------------------------
BEGIN;

-- Uniform number in [0, 1) from text. Same input, same output.
CREATE FUNCTION pg_temp.u(seed TEXT) RETURNS DOUBLE PRECISION AS $fn$
    SELECT (('x' || substr(md5(seed), 1, 8))::BIT(32)::BIGINT) / 4294967296.0;
$fn$ LANGUAGE sql IMMUTABLE;

-- 1. Hire dates that make the history possible.
WITH moved AS (
    UPDATE Employee e
    SET hired_at = DATE '2026-09-01' - (1 + floor(pg_temp.u('hire' || e.email) * 180))::INT
    WHERE e.email LIKE '%@seed.example.com'
      AND e.roleId IN (1, 2, 3)
      AND e.hired_at > DATE '2026-09-01'
    RETURNING e.id, e.hired_at
)
UPDATE EmployeeChange c
SET effective_date = moved.hired_at
FROM moved
WHERE c.employee_id = moved.id AND c.change_type = 'HIRED';

-- 2. Plan: one row per entry to insert.
CREATE TEMP TABLE plan (
    employee_id INT,
    created_by  INT,
    status      assistance_status,
    occurred_at TIMESTAMPTZ,
    work_date   DATE,
    reason      VARCHAR(255)
) ON COMMIT DROP;

INSERT INTO plan
WITH days AS (
    SELECT d::DATE AS day FROM generate_series(DATE '2026-09-02', DATE '2026-12-02', INTERVAL '1 day') AS d
    WHERE d::DATE NOT IN (DATE '2026-09-16', DATE '2026-11-16')
),
shifts AS (
    SELECT e.id AS employee_id, e.roleId, e.subsidiary_id, e.room_id, s.timezone,
           days.day, sd.entry_time, sd.exit_time,
           pg_temp.u(e.id || '|' || days.day || '|kind')  AS k,
           pg_temp.u(e.id || '|' || days.day || '|in')    AS t_in,
           pg_temp.u(e.id || '|' || days.day || '|out')   AS t_out,
           pg_temp.u(e.id || '|' || days.day || '|why')   AS t_why
    FROM Employee e
    JOIN Subsidiary s   ON s.uniqueId = e.subsidiary_id
    CROSS JOIN days
    JOIN ScheduleDay sd ON sd.scheduleId = e.schedule_id
                       AND sd.day::TEXT = (ARRAY['Mo','Tu','We','Th','Fr','Sa','Su'])[EXTRACT(ISODOW FROM days.day)::INT]
    WHERE e.roleId IN (1, 2, 3)
      AND days.day >= e.hired_at
      AND (e.terminated_at IS NULL OR days.day <= e.terminated_at)
      AND NOT EXISTS (
          SELECT 1 FROM AssistanceRecord a WHERE a.employee_id = e.id AND a.work_date = days.day)
),
arrivals AS (
    SELECT sh.*,
           CASE WHEN k < 0.05 THEN 'ABSENT' WHEN k < 0.17 THEN 'LATE' ELSE 'ON_TIME' END::assistance_status AS status,
           CASE
               WHEN k < 0.05 THEN make_interval(mins => 30)
               WHEN k < 0.17 THEN make_interval(mins => 11 + floor(t_in * 40)::INT)
               ELSE make_interval(mins => floor(t_in * 31)::INT - 20)        -- -20 to +10
           END AS offset_in
    FROM shifts sh
),
events AS (
    SELECT employee_id, roleId, subsidiary_id, room_id, day, status,
           ((day + entry_time) AT TIME ZONE timezone) + offset_in AS occurred_at,
           CASE status
               WHEN 'ABSENT' THEN (ARRAY['Enfermedad','Cita medica','Asunto familiar','Sin aviso'])[1 + floor(t_why * 4)::INT]
               WHEN 'LATE'   THEN (ARRAY['Trafico','Transporte publico','Lluvia','Cita medica'])[1 + floor(t_why * 4)::INT]
           END AS reason
    FROM arrivals
    UNION ALL
    SELECT employee_id, roleId, subsidiary_id, room_id, day, 'EXITED',
           ((day + exit_time) AT TIME ZONE timezone) + make_interval(mins => floor(t_out * 36)::INT - 5),  -- -5 to +30
           NULL
    FROM arrivals
    WHERE status <> 'ABSENT'
)
SELECT ev.employee_id,
       COALESCE(
           CASE ev.roleId
               WHEN 1 THEN (SELECT MIN(c.id) FROM Employee c
                            WHERE c.roleId = 2 AND c.room_id = ev.room_id AND c.subsidiary_id = ev.subsidiary_id)
               WHEN 2 THEN (SELECT MIN(m.id) FROM Employee m
                            WHERE m.roleId = 3 AND m.subsidiary_id = ev.subsidiary_id)
           END,
           ev.employee_id),
       ev.status, ev.occurred_at, ev.day, ev.reason
FROM events ev
WHERE ev.occurred_at <= CURRENT_TIMESTAMP;

-- 3. Insert. One RecordMetadata per entry, created when the event happened.
DO $seed$
DECLARE
    p       RECORD;
    meta_id INT;
BEGIN
    FOR p IN SELECT * FROM plan ORDER BY employee_id, occurred_at LOOP
        INSERT INTO RecordMetadata (created_by, lastly_updated_by, created_at, lastly_updated_at)
        VALUES (p.created_by, p.created_by, p.occurred_at, p.occurred_at)
        RETURNING id INTO meta_id;
        -- room_id and schedule_id are filled by trg_assistance_fill from the employee.
        INSERT INTO AssistanceRecord (employee_id, record_meta_id, status, occurred_at, work_date, reason)
        VALUES (p.employee_id, meta_id, p.status, p.occurred_at, p.work_date, p.reason);
    END LOOP;

    -- Integrity checks. Any failure aborts and rolls back the whole script.
    IF EXISTS (
        SELECT 1 FROM AssistanceRecord x
        JOIN Employee e ON e.id = x.employee_id
        WHERE x.work_date < e.hired_at OR x.work_date > COALESCE(e.terminated_at, DATE '9999-12-31')
    ) THEN
        RAISE EXCEPTION 'seed check failed: attendance outside the employment period';
    END IF;
    IF EXISTS (SELECT 1 FROM AssistanceRecord WHERE occurred_at > CURRENT_TIMESTAMP) THEN
        RAISE EXCEPTION 'seed check failed: attendance in the future';
    END IF;
    IF EXISTS (
        SELECT 1 FROM AssistanceRecord x
        JOIN Employee e ON e.id = x.employee_id
        JOIN Subsidiary s ON s.uniqueId = e.subsidiary_id
        WHERE x.work_date <> (x.occurred_at AT TIME ZONE s.timezone)::DATE
    ) THEN
        RAISE EXCEPTION 'seed check failed: work_date does not match occurred_at in the site time zone';
    END IF;
    IF EXISTS (
        SELECT 1 FROM AssistanceRecord x
        WHERE x.status = 'EXITED' AND NOT EXISTS (
            SELECT 1 FROM AssistanceRecord a
            WHERE a.employee_id = x.employee_id AND a.work_date = x.work_date
              AND a.status IN ('ON_TIME', 'LATE') AND a.occurred_at < x.occurred_at)
    ) THEN
        RAISE EXCEPTION 'seed check failed: an exit without an earlier arrival';
    END IF;
    IF EXISTS (
        SELECT 1 FROM AssistanceRecord x
        WHERE x.status = 'ABSENT' AND EXISTS (
            SELECT 1 FROM AssistanceRecord a
            WHERE a.employee_id = x.employee_id AND a.work_date = x.work_date AND a.status = 'EXITED')
    ) THEN
        RAISE EXCEPTION 'seed check failed: an absent employee has an exit';
    END IF;
    IF EXISTS (
        SELECT 1 FROM AssistanceRecord x
        WHERE (x.status = 'ABSENT' AND x.reason IS NULL)
           OR (x.status IN ('ON_TIME', 'EXITED') AND x.reason IS NOT NULL)
    ) THEN
        RAISE EXCEPTION 'seed check failed: an absence without reason, or a reason on an ON_TIME or EXITED entry';
    END IF;
    IF EXISTS (
        SELECT 1 FROM AssistanceRecord x
        JOIN Employee e ON e.id = x.employee_id
        WHERE e.roleId = 4 OR e.subsidiary_id = 0
    ) THEN
        RAISE EXCEPTION 'seed check failed: attendance for a Director or the Null subsidiary';
    END IF;
    IF EXISTS (
        SELECT 1 FROM AssistanceRecord x
        JOIN Employee e ON e.id = x.employee_id
        JOIN RecordMetadata m ON m.id = x.record_meta_id
        JOIN Employee c ON c.id = m.created_by
        WHERE c.id <> e.id AND (
            c.subsidiary_id <> e.subsidiary_id
            OR c.roleId NOT IN (2, 3)
            OR (c.roleId = 2 AND c.room_id IS DISTINCT FROM e.room_id))
    ) THEN
        RAISE EXCEPTION 'seed check failed: an entry was registered by someone out of scope';
    END IF;
    IF EXISTS (
        SELECT 1 FROM AssistanceRecord x
        JOIN Employee e ON e.id = x.employee_id
        WHERE x.room_id IS DISTINCT FROM NULLIF(e.room_id, 0)
           OR x.schedule_id IS DISTINCT FROM e.schedule_id
    ) THEN
        RAISE EXCEPTION 'seed check failed: room or schedule snapshot differs from the employee';
    END IF;
    IF EXISTS (
        SELECT 1 FROM Employee e JOIN EmployeeChange c ON c.employee_id = e.id AND c.change_type = 'HIRED'
        WHERE c.effective_date <> e.hired_at
    ) THEN
        RAISE EXCEPTION 'seed check failed: HIRED history does not match hired_at';
    END IF;
END
$seed$;

COMMIT;
