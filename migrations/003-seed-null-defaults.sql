-- ---------------------------------------------------------------
-- Null-object defaults. Used when an employee is created without a
-- room, role or subsidiary, so the foreign keys always resolve.
-- They use id 0 explicitly: the identity sequences start at 1, so
-- they never collide with real rows, and code can reference id 0.
-- Order matters: Room references Subsidiary.
-- ---------------------------------------------------------------
INSERT INTO Role (id, name, description)
OVERRIDING SYSTEM VALUE
VALUES (0, 'Null', 'Default role when none is assigned');

INSERT INTO Subsidiary (uniqueId, name, direction)
OVERRIDING SYSTEM VALUE
VALUES (0, 'Null', 'Default subsidiary when none is assigned');

INSERT INTO Room (uniqueId, subsidiary_id, name, required_personal, direction)
OVERRIDING SYSTEM VALUE
VALUES (0, 0, 'Null', 0, 'Default room when none is assigned');

-- ---------------------------------------------------------------
-- Column defaults: new rows point at the Null rows unless a value
-- is given. Only foreign keys that have a Null row are covered.
-- ---------------------------------------------------------------
ALTER TABLE Room     ALTER COLUMN subsidiary_id SET DEFAULT 0;
ALTER TABLE Employee ALTER COLUMN subsidiary_id SET DEFAULT 0;
ALTER TABLE Employee ALTER COLUMN room_id       SET DEFAULT 0;
ALTER TABLE Employee ALTER COLUMN roleId        SET DEFAULT 0;
