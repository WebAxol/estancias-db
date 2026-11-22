-- ---------------------------------------------------------------
-- DEVELOPMENT SEED DATA. NEVER RUN THIS IN PRODUCTION.
--
-- Not a migration: it lives outside migrations/ so the Postgres image
-- does not run it on init. Apply it by hand after the migrations:
--   docker compose exec -T db psql -U estancias_user -d estancias < seeds/dev-seed.sql
--
-- Every user shares the password:  Password123!
-- Safe to run more than once: existing rows are skipped.
--
-- Contents: 2 subsidiaries, 4 rooms, 20 employees
--   1 Director, 2 Managers (1 per subsidiary), 4 Coordinators, 13 Employees
-- Role ids come from 002-seed-roles.sql:
--   1 Employee, 2 Coordinator, 3 Manager, 4 Director
-- ---------------------------------------------------------------
BEGIN;

INSERT INTO Subsidiary (name, direction)
SELECT v.name, v.direction
FROM (VALUES
    ('Seed Norte', 'Av. Norte 100, Monterrey'),
    ('Seed Sur',   'Calle Sur 200, Guadalajara')
) AS v(name, direction)
WHERE NOT EXISTS (SELECT 1 FROM Subsidiary s WHERE s.name = v.name);

INSERT INTO Room (subsidiary_id, name, required_personal, direction)
SELECT s.uniqueId, v.room, v.required_personal, v.direction
FROM (VALUES
    ('Seed Norte', 'Norte A1', 4, 'Planta baja'),
    ('Seed Norte', 'Norte A2', 3, 'Primer piso'),
    ('Seed Sur',   'Sur B1',   4, 'Planta baja'),
    ('Seed Sur',   'Sur B2',   3, 'Primer piso')
) AS v(subsidiary, room, required_personal, direction)
JOIN Subsidiary s ON s.name = v.subsidiary
WHERE NOT EXISTS (
    SELECT 1 FROM Room r WHERE r.subsidiary_id = s.uniqueId AND r.name = v.room
);

-- room NULL means "no room": the employee gets the Null room (id 0).
INSERT INTO Employee (subsidiary_id, room_id, roleId, name, email, password_hash)
SELECT s.uniqueId, COALESCE(r.uniqueId, 0), v.role_id, v.name, v.email,
       '$2b$12$ZLffUB8prvJsAyIOqxukp.IuEeaOamkUTn19xNxv0ES0vpD0BWXgy'
FROM (VALUES
    -- Director
    ('Seed Norte', NULL,       4, 'Diego Director',      'director@seed.example.com'),
    -- Managers
    ('Seed Norte', NULL,       3, 'Marta Norte',         'manager.norte@seed.example.com'),
    ('Seed Sur',   NULL,       3, 'Manuel Sur',          'manager.sur@seed.example.com'),
    -- Coordinators
    ('Seed Norte', 'Norte A1', 2, 'Carla Coordinadora',  'coord.norte1@seed.example.com'),
    ('Seed Norte', 'Norte A2', 2, 'Carlos Coordinador',  'coord.norte2@seed.example.com'),
    ('Seed Sur',   'Sur B1',   2, 'Camila Coordinadora', 'coord.sur1@seed.example.com'),
    ('Seed Sur',   'Sur B2',   2, 'Cesar Coordinador',   'coord.sur2@seed.example.com'),
    -- Employees, Seed Norte
    ('Seed Norte', 'Norte A1', 1, 'Ana Lopez',           'ana.lopez@seed.example.com'),
    ('Seed Norte', 'Norte A1', 1, 'Bruno Diaz',          'bruno.diaz@seed.example.com'),
    ('Seed Norte', 'Norte A1', 1, 'Carmen Ruiz',         'carmen.ruiz@seed.example.com'),
    ('Seed Norte', 'Norte A2', 1, 'Daniel Soto',         'daniel.soto@seed.example.com'),
    ('Seed Norte', 'Norte A2', 1, 'Elena Vega',          'elena.vega@seed.example.com'),
    ('Seed Norte', 'Norte A2', 1, 'Fabian Mora',         'fabian.mora@seed.example.com'),
    -- Employees, Seed Sur
    ('Seed Sur',   'Sur B1',   1, 'Gabriela Rios',       'gabriela.rios@seed.example.com'),
    ('Seed Sur',   'Sur B1',   1, 'Hector Luna',         'hector.luna@seed.example.com'),
    ('Seed Sur',   'Sur B1',   1, 'Irene Castro',        'irene.castro@seed.example.com'),
    ('Seed Sur',   'Sur B1',   1, 'Javier Pena',         'javier.pena@seed.example.com'),
    ('Seed Sur',   'Sur B2',   1, 'Karla Ortega',        'karla.ortega@seed.example.com'),
    ('Seed Sur',   'Sur B2',   1, 'Luis Herrera',        'luis.herrera@seed.example.com'),
    ('Seed Sur',   'Sur B2',   1, 'Monica Salas',        'monica.salas@seed.example.com')
) AS v(subsidiary, room, role_id, name, email)
JOIN Subsidiary s ON s.name = v.subsidiary
LEFT JOIN Room r ON r.subsidiary_id = s.uniqueId AND r.name = v.room
ON CONFLICT (email) DO NOTHING;

COMMIT;
