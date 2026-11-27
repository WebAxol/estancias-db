-- ---------------------------------------------------------------
-- Time handling.
-- 1. Timestamps become TIMESTAMPTZ. 001-init.sql used TIMESTAMP, which stores no
--    zone and silently depends on whoever wrote the row. Existing values were
--    written as UTC, so they are converted with AT TIME ZONE 'UTC'.
-- 2. The database session time zone is pinned to UTC, so clients that send naive
--    datetimes (the API sends naive UTC) keep working.
-- 3. Each subsidiary has an IANA time zone. A "work day" is a calendar day in the
--    subsidiary's zone, not in UTC (see 007-attendance-integrity.sql). With UTC days,
--    an afternoon shift (14:00-21:00 in Mexico City, 20:00-03:00 UTC) would be split
--    across two days.
-- ---------------------------------------------------------------
BEGIN;

DO $$
BEGIN
    EXECUTE format('ALTER DATABASE %I SET timezone TO ''UTC''', current_database());
END
$$;

ALTER TABLE RecordMetadata
    ALTER COLUMN created_at        TYPE TIMESTAMPTZ USING created_at        AT TIME ZONE 'UTC',
    ALTER COLUMN lastly_updated_at TYPE TIMESTAMPTZ USING lastly_updated_at AT TIME ZONE 'UTC';

ALTER TABLE EmployeeCapacitation
    ALTER COLUMN accreditedAt TYPE TIMESTAMPTZ USING accreditedAt AT TIME ZONE 'UTC',
    ALTER COLUMN expiresAt    TYPE TIMESTAMPTZ USING expiresAt    AT TIME ZONE 'UTC';

ALTER TABLE Subsidiary
    ADD COLUMN timezone VARCHAR(64) NOT NULL DEFAULT 'America/Mexico_City';

COMMIT;
