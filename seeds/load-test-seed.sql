-- ---------------------------------------------------------------
-- LOAD TEST SEED DATA. NEVER RUN THIS IN PRODUCTION.
--
-- Not a migration: it lives outside migrations/ so the Postgres image
-- does not run it on init. Apply it by hand after the migrations:
--   docker compose exec -T db psql -v ON_ERROR_STOP=1 -U estancias_user -d estancias < seeds/load-test-seed.sql
--
-- Every user shares the password:  Password123!
-- Safe to run more than once: a site named `Load <n>` that already exists is
-- skipped, and only employees without any attendance record get attendance.
-- It does not need dev-seed.sql, but both can be loaded together.
--
-- Contents:
--   1 Director (subsidiary 0 / room 0), director.load@load.example.com
--   60 subsidiaries named `Load 1` to `Load 60`, each with 3 to 5 rooms
--   per subsidiary, 21 to 23 employees (about 22): 1 Encargado (Manager),
--     1 Coordinator per room and the rest regular Employees.
--     Emails: encargado.load.<n>@, coordinador.load.<n>.<room>@, load.<n>.<k>@load.example.com
--   2 schedules, Morning and Afternoon, Monday to Friday (shared with dev-seed.sql)
--   30 work days of attendance per employee, the last 30 weekdays before today:
--     85% ON_TIME, 10% LATE, 5% ABSENT
--   about 15% of the rooms have required_personal = headcount + 1, so they are
--   below their minimum on every day. The other rooms need half of their
--   headcount (rounded up), which a 5% absence rate almost never breaks.
-- The generator is seeded (setseed), so a fresh database always gets the same
-- structure and the same status for each employee and day. The dates move with
-- the day the script runs.
-- Checks run at the end of the script and the whole script is rolled back if
-- one fails.
--
-- Role ids come from 002-seed-roles.sql:
--   1 Employee, 2 Coordinator, 3 Manager (Encargado), 4 Director
-- ---------------------------------------------------------------
BEGIN;

-- Helper that exists only for this session (same as dev-seed.sql).
CREATE FUNCTION pg_temp.add_employee(
    p_subsidiary_id INT, p_room_id INT, p_role_id INT, p_name TEXT, p_email TEXT
) RETURNS VOID AS $fn$
    INSERT INTO Employee (subsidiary_id, room_id, roleId, name, email, password_hash)
    VALUES (p_subsidiary_id, p_room_id, p_role_id, p_name, p_email,
            '$2b$12$ZLffUB8prvJsAyIOqxukp.IuEeaOamkUTn19xNxv0ES0vpD0BWXgy')
    ON CONFLICT (email) DO NOTHING;
$fn$ LANGUAGE sql;

DO $seed$
DECLARE
    firsts TEXT[] := ARRAY[
        'Ana','Bruno','Carmen','Daniel','Elena','Fabian','Gabriela','Hector','Irene','Javier',
        'Karla','Luis','Monica','Nestor','Olga','Pablo','Queta','Rafael','Sofia','Tomas',
        'Ursula','Victor','Wendy','Ximena','Yahir','Zoe','Andres','Beatriz','Cristian','Dulce'];
    lasts TEXT[] := ARRAY[
        'Lopez','Diaz','Ruiz','Soto','Vega','Mora','Rios','Luna','Castro','Pena',
        'Ortega','Herrera','Salas','Navarro','Flores','Reyes','Cruz','Ramos','Medina','Aguilar'];
    director_id INT;
    sched_ids   INT[];
    meta_id     INT;
    sched_id    INT;
    sub_id      INT;
    room_id     INT;
    room_ids    INT[];
    n_rooms     INT;
    n_employees INT;
    n_regular   INT;
    s INT;
    r INT;
    k INT;
    first_name  TEXT;
    last_name   TEXT;
BEGIN
    PERFORM setseed(0.42);

    -- Director: no real subsidiary, so it uses the Null subsidiary and room (id 0).
    PERFORM pg_temp.add_employee(0, 0, 4, 'Laura Load Director', 'director.load@load.example.com');
    SELECT id INTO director_id FROM Employee WHERE email = 'director.load@load.example.com';

    -- Schedules, created only if dev-seed.sql did not already create them.
    FOR s IN 1..2 LOOP
        IF NOT EXISTS (SELECT 1 FROM Schedule WHERE name = CASE s WHEN 1 THEN 'Morning' ELSE 'Afternoon' END) THEN
            INSERT INTO RecordMetadata (created_by, lastly_updated_by)
            VALUES (director_id, director_id) RETURNING id INTO meta_id;
            INSERT INTO Schedule (name, record_meta_id)
            VALUES (CASE s WHEN 1 THEN 'Morning' ELSE 'Afternoon' END, meta_id)
            RETURNING id INTO sched_id;
            INSERT INTO ScheduleDay (scheduleId, day, entry_time, exit_time)
            SELECT sched_id, d,
                   CASE s WHEN 1 THEN TIME '07:00' ELSE TIME '14:00' END,
                   CASE s WHEN 1 THEN TIME '14:00' ELSE TIME '21:00' END
            FROM unnest(ARRAY['Mo','Tu','We','Th','Fr']::day_of_week[]) AS d;
        END IF;
    END LOOP;
    sched_ids := ARRAY(SELECT id FROM Schedule WHERE name IN ('Morning', 'Afternoon') ORDER BY name DESC);

    -- Subsidiaries, rooms and staff.
    FOR s IN 1..60 LOOP
        IF EXISTS (SELECT 1 FROM Subsidiary WHERE name = 'Load ' || s) THEN
            CONTINUE;
        END IF;

        INSERT INTO Subsidiary (name, direction)
        VALUES ('Load ' || s, 'Calle Carga ' || s)
        RETURNING uniqueId INTO sub_id;

        n_rooms := 3 + floor(random() * 3)::INT;               -- 3 to 5
        room_ids := ARRAY[]::INT[];
        FOR r IN 1..n_rooms LOOP
            INSERT INTO Room (subsidiary_id, name, required_personal, direction)
            VALUES (sub_id, 'Load ' || s || ' Sala ' || r, 0, 'Piso ' || r)
            RETURNING uniqueId INTO room_id;
            room_ids := room_ids || room_id;
        END LOOP;

        n_employees := 21 + floor(random() * 3)::INT;          -- 21 to 23
        n_regular := n_employees - 1 - n_rooms;

        PERFORM pg_temp.add_employee(
            sub_id, room_ids[1 + floor(random() * n_rooms)::INT], 3,
            'Encargado Load ' || s, 'encargado.load.' || s || '@load.example.com');

        FOR r IN 1..n_rooms LOOP
            PERFORM pg_temp.add_employee(
                sub_id, room_ids[r], 2,
                'Coordinador Load ' || s || ' Sala ' || r,
                'coordinador.load.' || s || '.' || r || '@load.example.com');
        END LOOP;

        FOR k IN 1..n_regular LOOP
            first_name := firsts[1 + floor(random() * array_length(firsts, 1))::INT];
            last_name  := lasts[1 + floor(random() * array_length(lasts, 1))::INT];
            PERFORM pg_temp.add_employee(
                sub_id, room_ids[1 + floor(random() * n_rooms)::INT], 1,
                first_name || ' ' || last_name,
                'load.' || s || '.' || k || '@load.example.com');
        END LOOP;

        -- About 15% of the rooms can never be covered: they need one more person
        -- than they have. The rest need half of their headcount, rounded up.
        UPDATE Room SET required_personal = (
            SELECT CASE WHEN random() < 0.15 THEN count(*) + 1
                        ELSE greatest(1, ceil(count(*) / 2.0)::INT) END
            FROM Employee e WHERE e.room_id = Room.uniqueId
        ) WHERE subsidiary_id = sub_id;
    END LOOP;

    UPDATE Employee
    SET schedule_id = sched_ids[1 + floor(random() * 2)::INT]
    WHERE email LIKE '%@load.example.com' AND schedule_id IS NULL AND roleId <> 4;

    UPDATE Employee e
    SET personnel_type_id = CASE e.roleId
        WHEN 3 THEN (SELECT id FROM PersonnelType WHERE name = 'Administrative staff')
        WHEN 2 THEN (SELECT id FROM PersonnelType WHERE name = 'Coordinator')
        ELSE (SELECT id FROM PersonnelType
              WHERE name IN ('Lead teacher', 'Assistant', 'Kitchen staff', 'Cleaning staff')
              ORDER BY md5(e.id::TEXT || name) LIMIT 1)
    END
    WHERE e.email LIKE '%@load.example.com' AND e.roleId IN (1, 2, 3) AND e.personnel_type_id = 0;
END
$seed$;

-- Attendance: one record per employee and work day, for employees that have none yet.
-- Rows are built in a temp table first so that each record gets its own metadata id.
CREATE TEMP TABLE load_attendance ON COMMIT DROP AS
WITH days AS (
    SELECT d::DATE AS work_date
    FROM generate_series(CURRENT_DATE - 60, CURRENT_DATE - 1, INTERVAL '1 day') AS d
    WHERE extract(isodow FROM d) < 6
    ORDER BY d DESC
    LIMIT 30
), staff AS (
    SELECT e.id AS employee_id, e.room_id, e.schedule_id, s.timezone,
           (SELECT min(sd.entry_time) FROM ScheduleDay sd WHERE sd.scheduleId = e.schedule_id) AS entry_time
    FROM Employee e JOIN Subsidiary s ON s.uniqueId = e.subsidiary_id
    WHERE e.email LIKE '%@load.example.com' AND e.roleId <> 4
      AND NOT EXISTS (SELECT 1 FROM AssistanceRecord a WHERE a.employee_id = e.id)
), rolled AS (
    SELECT st.*, d.work_date, x.r, x.jitter
    FROM staff st CROSS JOIN days d
    CROSS JOIN LATERAL (SELECT random() AS r, floor(random() * 30)::INT AS jitter OFFSET 0) x
)
SELECT employee_id, room_id, schedule_id, work_date,
       nextval(pg_get_serial_sequence('recordmetadata', 'id'))::INT AS meta_id,
       CASE WHEN r < 0.85 THEN 'ON_TIME' WHEN r < 0.95 THEN 'LATE' ELSE 'ABSENT' END::assistance_status AS status,
       (work_date + entry_time) AT TIME ZONE timezone
           + CASE WHEN r < 0.85 THEN make_interval(mins => -jitter / 3)
                  WHEN r < 0.95 THEN make_interval(mins => 5 + jitter)
                  ELSE INTERVAL '0' END AS occurred_at
FROM rolled;

INSERT INTO RecordMetadata (id, created_by, lastly_updated_by, created_at, lastly_updated_at)
OVERRIDING SYSTEM VALUE
SELECT l.meta_id, dir.id, dir.id, l.occurred_at, l.occurred_at
FROM load_attendance l
CROSS JOIN (SELECT id FROM Employee WHERE email = 'director.load@load.example.com') dir;

INSERT INTO AssistanceRecord (employee_id, record_meta_id, status, occurred_at, work_date,
                              room_id, schedule_id, reason)
SELECT employee_id, meta_id, status, occurred_at, work_date, NULLIF(room_id, 0), schedule_id,
       CASE status WHEN 'LATE' THEN 'Load test: late arrival'
                   WHEN 'ABSENT' THEN 'Load test: absence' END
FROM load_attendance;

-- Integrity checks. Any failure aborts and rolls back the whole script.
DO $check$
DECLARE
    n_sites INT;
    n_rec   INT;
    p_ok    NUMERIC;
    p_late  NUMERIC;
    p_abs   NUMERIC;
    p_below NUMERIC;
BEGIN
    SELECT count(*) INTO n_sites FROM Subsidiary WHERE name ~ '^Load [0-9]+$';
    IF n_sites < 60 THEN
        RAISE EXCEPTION 'seed check failed: % Load sites instead of 60', n_sites;
    END IF;

    IF EXISTS (
        SELECT 1 FROM Employee e JOIN Room r ON r.uniqueId = e.room_id
        WHERE e.email LIKE '%@load.example.com' AND r.subsidiary_id <> e.subsidiary_id
    ) THEN
        RAISE EXCEPTION 'seed check failed: an employee is in a room of another subsidiary';
    END IF;

    IF EXISTS (
        SELECT 1 FROM Subsidiary s
        WHERE s.name ~ '^Load [0-9]+$' AND (
            (SELECT count(*) FROM Room r WHERE r.subsidiary_id = s.uniqueId) NOT BETWEEN 3 AND 5
            OR (SELECT count(*) FROM Employee e WHERE e.subsidiary_id = s.uniqueId) NOT BETWEEN 21 AND 23
            OR (SELECT count(*) FROM Employee e WHERE e.subsidiary_id = s.uniqueId AND e.roleId = 3) <> 1
            OR EXISTS (
                SELECT 1 FROM Room r WHERE r.subsidiary_id = s.uniqueId AND NOT EXISTS (
                    SELECT 1 FROM Employee e WHERE e.room_id = r.uniqueId AND e.roleId = 2)
            )
        )
    ) THEN
        RAISE EXCEPTION 'seed check failed: room or employee counts out of range';
    END IF;

    -- Statistics are only meaningful when this run created the data.
    SELECT count(*),
           avg((status = 'ON_TIME')::INT), avg((status = 'LATE')::INT), avg((status = 'ABSENT')::INT)
    INTO n_rec, p_ok, p_late, p_abs
    FROM load_attendance;
    IF n_rec > 0 THEN
        IF abs(p_ok - 0.85) > 0.02 OR abs(p_late - 0.10) > 0.02 OR abs(p_abs - 0.05) > 0.02 THEN
            RAISE EXCEPTION 'seed check failed: status mix %/%/%', p_ok, p_late, p_abs;
        END IF;
        IF EXISTS (SELECT 1 FROM load_attendance GROUP BY employee_id HAVING count(*) <> 30) THEN
            RAISE EXCEPTION 'seed check failed: an employee does not have 30 work days';
        END IF;
        -- Share of (room, day) pairs below the minimum, present = ON_TIME or LATE.
        SELECT avg((coalesce(c.present, 0) < r.required_personal)::INT) INTO p_below
        FROM Room r
        JOIN Subsidiary s ON s.uniqueId = r.subsidiary_id AND s.name ~ '^Load [0-9]+$'
        CROSS JOIN (SELECT DISTINCT work_date FROM load_attendance) d
        LEFT JOIN (
            SELECT room_id, work_date, count(*) FILTER (WHERE status <> 'ABSENT') AS present
            FROM load_attendance GROUP BY room_id, work_date
        ) c ON c.room_id = r.uniqueId AND c.work_date = d.work_date;
        IF p_below NOT BETWEEN 0.08 AND 0.25 THEN
            RAISE EXCEPTION 'seed check failed: % of room days below minimum', p_below;
        END IF;
    END IF;
END
$check$;

COMMIT;
