-- ---------------------------------------------------------------
-- Amendment to coordinator-permission-overrides: permission catalogue
-- metadata (Permission.title/description) and per-role overridability
-- (RolePermission.overridable). title/description describe the permission
-- itself regardless of role; overridable lives on RolePermission because the
-- same permission's deniability can differ by role.
-- Source of truth: api/.kiro/specs/coordinator-permission-overrides/design.md
-- (Amendment: Permission catalogue metadata and per-role overridability).
-- ---------------------------------------------------------------
BEGIN;

ALTER TABLE Permission
    ADD COLUMN title TEXT,
    ADD COLUMN description TEXT;

ALTER TABLE RolePermission
    ADD COLUMN overridable BOOLEAN NOT NULL DEFAULT false;

-- Backfill title/description for every existing permission (requirement 10.4).
-- Spanish copy, one UPDATE per name so a typo in a name is a silent no-op
-- rather than a wrong row; requirement 13.6 (fail on a mismatched name) is
-- handled separately for the four overridable rows below, where a silent
-- no-op is not acceptable.
UPDATE Permission SET
    title = 'Registrar asistencia local',
    description = 'Registrar la asistencia en la estancia del usuario: entrada/salida individual y pase de asistencia para toda la estancia o un subconjunto de empleados.'
WHERE name = 'write.attendance.local';

UPDATE Permission SET
    title = 'Consultar asistencia local',
    description = 'Consultar la asistencia y cobertura de la estancia del usuario.'
WHERE name = 'read.attendance.local';

UPDATE Permission SET
    title = 'Consultar asistencia global',
    description = 'Consultar la asistencia y cobertura de todas las estancias.'
WHERE name = 'read.attendance.global';

UPDATE Permission SET
    title = 'Registrar personal local',
    description = 'Dar de alta y modificar al personal de la estancia del usuario.'
WHERE name = 'write.employee.local';

UPDATE Permission SET
    title = 'Registrar personal global',
    description = 'Dar de alta personal en cualquier estancia, asignándolo a la estancia indicada.'
WHERE name = 'write.employee.global';

UPDATE Permission SET
    title = 'Consultar personal local',
    description = 'Consultar el personal y sus cambios (altas, bajas) de la estancia del usuario.'
WHERE name = 'read.employee.local';

UPDATE Permission SET
    title = 'Consultar personal global',
    description = 'Consultar el personal y sus cambios de todas las estancias.'
WHERE name = 'read.employee.global';

UPDATE Permission SET
    title = 'Registrar incidentes local',
    description = 'Registrar incidentes en la estancia del usuario.'
WHERE name = 'write.incident.local';

UPDATE Permission SET
    title = 'Consultar incidentes local',
    description = 'Consultar los incidentes de la estancia del usuario.'
WHERE name = 'read.incident.local';

UPDATE Permission SET
    title = 'Consultar incidentes global',
    description = 'Consultar los incidentes de todas las estancias.'
WHERE name = 'read.incident.global';

UPDATE Permission SET
    title = 'Crear cursos local',
    description = 'Crear cursos de capacitación en la estancia del usuario.'
WHERE name = 'write.capacitation.local';

UPDATE Permission SET
    title = 'Crear cursos global',
    description = 'Crear cursos de capacitación en cualquier estancia.'
WHERE name = 'write.capacitation.global';

UPDATE Permission SET
    title = 'Consultar cursos local',
    description = 'Consultar los cursos de capacitación de la estancia del usuario.'
WHERE name = 'read.capacitation.local';

UPDATE Permission SET
    title = 'Consultar cursos global',
    description = 'Consultar los cursos de capacitación de todas las estancias.'
WHERE name = 'read.capacitation.global';

UPDATE Permission SET
    title = 'Asignar cursos local',
    description = 'Asignar un curso de capacitación a empleados de la estancia del usuario.'
WHERE name = 'write.employee_capacitation.local';

UPDATE Permission SET
    title = 'Consultar progreso de cursos local',
    description = 'Consultar las asignaciones de cursos y el avance de los empleados de la estancia del usuario.'
WHERE name = 'read.employee_capacitation.local';

UPDATE Permission SET
    title = 'Consultar progreso de cursos global',
    description = 'Consultar las asignaciones de cursos y el avance de los empleados de todas las estancias.'
WHERE name = 'read.employee_capacitation.global';

UPDATE Permission SET
    title = 'Registrar alias de rol local',
    description = 'Registrar un alias de presentación para un rol en la estancia del usuario.'
WHERE name = 'write.role_alias.local';

UPDATE Permission SET
    title = 'Consultar reportes local',
    description = 'Consultar los reportes de asistencia, ausencias, incidentes, altas y bajas, y rotación de la estancia del usuario, y exportarlos como CSV.'
WHERE name = 'read.report.local';

UPDATE Permission SET
    title = 'Consultar reportes global',
    description = 'Consultar los mismos reportes para todas las estancias.'
WHERE name = 'read.report.global';

UPDATE Permission SET
    title = 'Consultar resumen de coordinadores local',
    description = 'Consultar el resumen de coordinadores, sus salones e incidentes de la estancia del usuario.'
WHERE name = 'read.coordinator.local';

UPDATE Permission SET
    title = 'Consultar resumen de coordinadores global',
    description = 'Consultar el mismo resumen para todas las estancias.'
WHERE name = 'read.coordinator.global';

UPDATE Permission SET
    title = 'Consultar solicitudes ARCO',
    description = 'Consultar las solicitudes de Acceso, Rectificación, Cancelación y Oposición de datos personales.'
WHERE name = 'read.arco_request.global';

UPDATE Permission SET
    title = 'Resolver solicitudes ARCO',
    description = 'Registrar la resolución de una solicitud de Acceso, Rectificación, Cancelación u Oposición de datos personales.'
WHERE name = 'write.arco_request.global';

UPDATE Permission SET
    title = 'Consultar permisos de empleado',
    description = 'Consultar los permisos individuales anulados de un coordinador. No tiene alcance propio; el alcance lo determina read.employee.local o read.employee.global.'
WHERE name = 'read.employee_permission';

UPDATE Permission SET
    title = 'Modificar permisos de empleado',
    description = 'Reemplazar el conjunto de permisos individuales anulados de un coordinador. No tiene alcance propio; el alcance lo determina write.employee.local o write.employee.global.'
WHERE name = 'write.employee_permission';

-- requirement 13.3: fail the migration instead of leaving a null row if the
-- catalogue ever gains a permission not covered by one of the UPDATEs above.
DO $$
DECLARE
    missing_count INT;
BEGIN
    SELECT count(*) INTO missing_count FROM Permission WHERE title IS NULL OR description IS NULL;
    IF missing_count > 0 THEN
        RAISE EXCEPTION 'migration 019: % Permission row(s) left without title/description', missing_count;
    END IF;
END $$;

ALTER TABLE Permission
    ALTER COLUMN title SET NOT NULL,
    ALTER COLUMN description SET NOT NULL;

-- Backfill overridable=false everywhere (requirement 11.3, 13.3), then flip
-- exactly the four Coordinator rows (requirement 11.3, 11.4, 13.4).
UPDATE RolePermission SET overridable = false;

DO $$
DECLARE
    updated_count INT;
BEGIN
    UPDATE RolePermission rp
    SET overridable = true
    FROM Role r, Permission p
    WHERE rp.role_id = r.id
      AND rp.permission_id = p.uniqueId
      AND r.name = 'Coordinator'
      AND p.name IN (
          'read.attendance.local', 'write.attendance.local',
          'write.incident.local', 'write.capacitation.local'
      );
    -- requirement 13.6: fail instead of silently matching fewer than four
    -- rows, so a Permission.name/Role.name mismatch is caught at migration
    -- time, not at override time.
    GET DIAGNOSTICS updated_count = ROW_COUNT;
    IF updated_count <> 4 THEN
        RAISE EXCEPTION 'migration 019: expected 4 overridable Coordinator rows, matched %', updated_count;
    END IF;
END $$;

-- CREATE OR REPLACE drops only that one IF branch; the employee-is-Coordinator
-- check (requirement 1.3) and the RolePermission-membership check (requirement
-- 1.4) are copied over unchanged from migration 018, since the `overridable`
-- column does not change which permissions are *in* the Coordinator role's
-- RolePermission set, only which of those rows a Deny_Override is further
-- allowed to target. Deniability now lives entirely in the application-layer
-- check added by Requirement 12 (`permissions_not_overridable`, consulted
-- before the write); the trigger no longer duplicates it.
CREATE OR REPLACE FUNCTION check_employee_denied_permission() RETURNS TRIGGER AS $$
DECLARE
    emp_role_id    INT;
    coordinator_id INT := (SELECT id FROM Role WHERE name = 'Coordinator');
BEGIN
    SELECT roleId INTO emp_role_id FROM Employee WHERE id = NEW.employee_id;

    IF emp_role_id IS DISTINCT FROM coordinator_id THEN
        RAISE EXCEPTION 'employee % is not a Coordinator', NEW.employee_id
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

COMMIT;
