-- ---------------------------------------------------------------
-- RF-15: role aliases. A site manager renames the Manager and Coordinator roles for
-- their own site (for example "Directora de plantel"). Only roles marked aliasable can
-- have an alias, and only for a real subsidiary (not the Null one).
-- ---------------------------------------------------------------
BEGIN;

ALTER TABLE Role ADD COLUMN aliasable BOOLEAN NOT NULL DEFAULT FALSE;
UPDATE Role SET aliasable = TRUE WHERE name IN ('Coordinator', 'Manager');

CREATE TABLE RoleAlias (
    id             INT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    subsidiary_id  INT NOT NULL REFERENCES Subsidiary (uniqueId),
    role_id        INT NOT NULL REFERENCES Role (id),
    alias          VARCHAR(100) NOT NULL CHECK (btrim(alias) <> ''),
    record_meta_id INT NOT NULL UNIQUE REFERENCES RecordMetadata (id),
    UNIQUE (subsidiary_id, role_id)
);

CREATE FUNCTION check_role_alias() RETURNS TRIGGER AS $$
BEGIN
    IF NEW.subsidiary_id = 0 THEN
        RAISE EXCEPTION 'aliases cannot be set on the Null subsidiary'
            USING ERRCODE = 'check_violation';
    END IF;
    IF NOT EXISTS (SELECT 1 FROM Role r WHERE r.id = NEW.role_id AND r.aliasable) THEN
        RAISE EXCEPTION 'role % does not accept aliases', NEW.role_id
            USING ERRCODE = 'check_violation';
    END IF;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER trg_role_alias_check
    BEFORE INSERT OR UPDATE OF subsidiary_id, role_id ON RoleAlias
    FOR EACH ROW EXECUTE FUNCTION check_role_alias();

COMMIT;
