-- ---------------------------------------------------------------
-- DEVELOPMENT SEED DATA. NEVER RUN THIS IN PRODUCTION.
--
-- Not a migration: it lives outside migrations/ so the Postgres image
-- does not run it on init. Apply it by hand after the migrations:
--   docker compose exec -T db psql -U estancias_user -d estancias < seeds/dev-seed.sql
--
-- Every user shares the password:  Password123!
-- Safe to run more than once: existing rows are skipped. A subsidiary
-- that already exists is left untouched (its rooms and staff are not regenerated).
--
-- Contents:
--   2 Directors (subsidiary 0 / room 0, they oversee every site)
--   6 subsidiaries, each with 3 to 5 rooms
--   per subsidiary, 15 to 20 employees: 1 Encargado (Manager),
--     1 Coordinator per room and the rest regular Employees
--   2 schedules, Morning and Afternoon, Monday to Friday
-- Rooms and schedules are assigned at random. The generator is seeded
-- (setseed), so a fresh database always gets the same data.
-- The Encargado, every Coordinator and every Employee belong to a room of
-- their own subsidiary. This is checked at the end of the script and the
-- whole script is rolled back if it fails.
--
-- Role ids come from 002-seed-roles.sql:
--   1 Employee, 2 Coordinator, 3 Manager (Encargado), 4 Director
-- ---------------------------------------------------------------
BEGIN;

-- Helper that exists only for this session.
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
    cities TEXT[] := ARRAY[
        'Monterrey','Guadalajara','Ciudad de Mexico','Puebla','Queretaro','Merida'];
    streets TEXT[] := ARRAY[
        'Av. Constitucion 100','Av. Vallarta 200','Paseo de la Reforma 300',
        'Blvd. Atlixco 400','Av. Universidad 500','Calle 60 600'];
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

    -- Directors: no real subsidiary, so they use the Null subsidiary and room (id 0),
    -- which belong together.
    PERFORM pg_temp.add_employee(0, 0, 4, 'Diego Director',  'director1@seed.example.com');
    PERFORM pg_temp.add_employee(0, 0, 4, 'Daniela Directora', 'director2@seed.example.com');
    SELECT id INTO director_id FROM Employee WHERE email = 'director1@seed.example.com';

    -- Schedules. RecordMetadata needs an existing employee, hence the director first.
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
    FOR s IN 1..array_length(cities, 1) LOOP
        IF EXISTS (SELECT 1 FROM Subsidiary WHERE name = 'Seed ' || cities[s]) THEN
            CONTINUE;
        END IF;

        INSERT INTO Subsidiary (name, direction)
        VALUES ('Seed ' || cities[s], streets[s] || ', ' || cities[s])
        RETURNING uniqueId INTO sub_id;

        n_rooms := 3 + floor(random() * 3)::INT;               -- 3 to 5
        room_ids := ARRAY[]::INT[];
        FOR r IN 1..n_rooms LOOP
            INSERT INTO Room (subsidiary_id, name, required_personal, direction)
            VALUES (sub_id, cities[s] || ' Sala ' || r, 0, 'Piso ' || r)
            RETURNING uniqueId INTO room_id;
            room_ids := room_ids || room_id;
        END LOOP;

        n_employees := 15 + floor(random() * 6)::INT;          -- 15 to 20, all roles included
        n_regular := n_employees - 1 - n_rooms;

        -- One Encargado, in a random room of this subsidiary.
        PERFORM pg_temp.add_employee(
            sub_id, room_ids[1 + floor(random() * n_rooms)::INT], 3,
            'Encargado ' || cities[s], 'encargado.' || s || '@seed.example.com');

        -- One Coordinator per room.
        FOR r IN 1..n_rooms LOOP
            PERFORM pg_temp.add_employee(
                sub_id, room_ids[r], 2,
                'Coordinador ' || cities[s] || ' Sala ' || r,
                'coordinador.' || s || '.' || r || '@seed.example.com');
        END LOOP;

        -- Regular employees, each in a random room of this subsidiary.
        FOR k IN 1..n_regular LOOP
            first_name := firsts[1 + floor(random() * array_length(firsts, 1))::INT];
            last_name  := lasts[1 + floor(random() * array_length(lasts, 1))::INT];
            PERFORM pg_temp.add_employee(
                sub_id, room_ids[1 + floor(random() * n_rooms)::INT], 1,
                first_name || ' ' || last_name,
                lower(first_name) || '.' || lower(last_name) || '.' || s || '.' || k || '@seed.example.com');
        END LOOP;

        UPDATE Room SET required_personal = (
            SELECT count(*) FROM Employee e WHERE e.room_id = Room.uniqueId
        ) WHERE subsidiary_id = sub_id;
    END LOOP;

    -- Random schedule for every seeded employee that has none yet.
    UPDATE Employee
    SET schedule_id = sched_ids[1 + floor(random() * 2)::INT]
    WHERE email LIKE '%@seed.example.com' AND schedule_id IS NULL;

    -- Personnel type: follows the role for managers and coordinators, random for the rest.
    -- Directors keep Unspecified.
    UPDATE Employee e
    SET personnel_type_id = CASE e.roleId
        WHEN 3 THEN (SELECT id FROM PersonnelType WHERE name = 'Administrative staff')
        WHEN 2 THEN (SELECT id FROM PersonnelType WHERE name = 'Coordinator')
        ELSE (SELECT id FROM PersonnelType
              WHERE name IN ('Lead teacher', 'Assistant', 'Kitchen staff', 'Cleaning staff')
              ORDER BY md5(e.id::TEXT || name) LIMIT 1)
    END
    WHERE e.email LIKE '%@seed.example.com' AND e.roleId IN (1, 2, 3) AND e.personnel_type_id = 0;
    -- Integrity checks. Any failure aborts and rolls back the whole script.
    IF EXISTS (
        SELECT 1 FROM Employee e JOIN Room r ON r.uniqueId = e.room_id
        WHERE e.email LIKE '%@seed.example.com' AND r.subsidiary_id <> e.subsidiary_id
    ) THEN
        RAISE EXCEPTION 'seed check failed: an employee is in a room of another subsidiary';
    END IF;
    IF EXISTS (
        SELECT 1 FROM Subsidiary s
        WHERE s.name IN (SELECT 'Seed ' || c FROM unnest(cities) AS c) AND (
            (SELECT count(*) FROM Room r WHERE r.subsidiary_id = s.uniqueId) NOT BETWEEN 3 AND 5
            OR (SELECT count(*) FROM Employee e WHERE e.subsidiary_id = s.uniqueId) NOT BETWEEN 15 AND 20
            OR (SELECT count(*) FROM Employee e WHERE e.subsidiary_id = s.uniqueId AND e.roleId = 3) <> 1
            OR EXISTS (
                SELECT 1 FROM Room r WHERE r.subsidiary_id = s.uniqueId AND NOT EXISTS (
                    SELECT 1 FROM Employee e WHERE e.room_id = r.uniqueId AND e.roleId = 2)
            )
        )
    ) THEN
        RAISE EXCEPTION 'seed check failed: room or employee counts out of range';
    END IF;
END
$seed$;

COMMIT;
