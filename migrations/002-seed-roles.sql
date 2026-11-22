-- ---------------------------------------------------------------
-- Seed roles. Permissions are not assigned yet (RolePermission stays empty).
-- Identity order: Employee=1 (base), Coordinator=2, Manager=3, Director=4
-- ---------------------------------------------------------------
INSERT INTO Role (name, description) VALUES
    ('Employee',    'Base role assigned to every employee'),
    ('Coordinator', 'Coordinates the staff of a site'),
    ('Manager',     'Manages a site'),
    ('Director',    'Oversees all sites');
