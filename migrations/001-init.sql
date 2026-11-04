-- The database itself (estancias) is created by the postgres image via POSTGRES_DB.

-- ---------------------------------------------------------------
-- Enums
-- ---------------------------------------------------------------

-- Declaration order matches the diagram: Mo=1 ... Su=7
CREATE TYPE day_of_week AS ENUM ('Mo', 'Tu', 'We', 'Th', 'Fr', 'Sa', 'Su');

-- Declaration order matches the diagram: ON_TIME=1 ... ABSENT=4
CREATE TYPE assistance_status AS ENUM ('ON_TIME', 'LATE', 'EXITED', 'ABSENT');

-- ---------------------------------------------------------------
-- Roles and permissions
-- ---------------------------------------------------------------

CREATE TABLE Role (
    id          INT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    name        VARCHAR(100) NOT NULL,
    description VARCHAR(255)
);

CREATE TABLE Permission (
    uniqueId INT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    name     VARCHAR(100) NOT NULL
);

CREATE TABLE RolePermission (
    uniqueId      INT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    role_id       INT NOT NULL REFERENCES Role (id),
    permission_id INT NOT NULL REFERENCES Permission (uniqueId),
    UNIQUE (role_id, permission_id)
);

-- ---------------------------------------------------------------
-- Locations
-- ---------------------------------------------------------------

CREATE TABLE Subsidiary (
    uniqueId  INT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    name      VARCHAR(100) NOT NULL,
    direction VARCHAR(255)
);

CREATE TABLE Room (
    uniqueId          INT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    subsidiary_id     INT NOT NULL REFERENCES Subsidiary (uniqueId),
    name              VARCHAR(100) NOT NULL,
    required_personal INT NOT NULL DEFAULT 0,
    direction         VARCHAR(255)
);

-- ---------------------------------------------------------------
-- Employee
-- schedule_id FK is added after Schedule is created, because
-- Schedule -> RecordMetadata -> Employee forms a cycle.
-- ---------------------------------------------------------------

CREATE TABLE Employee (
    id            INT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    subsidiary_id INT NOT NULL REFERENCES Subsidiary (uniqueId),
    room_id       INT REFERENCES Room (uniqueId),
    roleId        INT NOT NULL REFERENCES Role (id),
    schedule_id   INT,
    name          VARCHAR(100) NOT NULL,
    email         VARCHAR(255) NOT NULL UNIQUE,
    password_hash VARCHAR(255) NOT NULL
);

-- ---------------------------------------------------------------
-- Record metadata (audit info shared by several entities)
-- ---------------------------------------------------------------

CREATE TABLE RecordMetadata (
    id                INT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    created_by        INT NOT NULL REFERENCES Employee (id),
    lastly_updated_by INT NOT NULL REFERENCES Employee (id),
    created_at        TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    lastly_updated_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    active            BOOLEAN NOT NULL DEFAULT TRUE
);

-- PostgreSQL has no ON UPDATE CURRENT_TIMESTAMP, so use a trigger.
CREATE FUNCTION set_lastly_updated_at() RETURNS TRIGGER AS $$
BEGIN
    NEW.lastly_updated_at = CURRENT_TIMESTAMP;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER trg_record_metadata_updated_at
    BEFORE UPDATE ON RecordMetadata
    FOR EACH ROW EXECUTE FUNCTION set_lastly_updated_at();

-- ---------------------------------------------------------------
-- Schedules
-- ---------------------------------------------------------------

CREATE TABLE Schedule (
    id             INT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    name           VARCHAR(100) NOT NULL,
    record_meta_id INT NOT NULL UNIQUE REFERENCES RecordMetadata (id)
);

ALTER TABLE Employee
    ADD CONSTRAINT fk_employee_schedule
    FOREIGN KEY (schedule_id) REFERENCES Schedule (id);

CREATE TABLE ScheduleDay (
    scheduleId INT NOT NULL REFERENCES Schedule (id),
    day        day_of_week NOT NULL,
    entry_time TIME NOT NULL,
    exit_time  TIME NOT NULL,
    PRIMARY KEY (scheduleId, day)
);

-- ---------------------------------------------------------------
-- Capacitations
-- ---------------------------------------------------------------

CREATE TABLE Capacitation (
    id             INT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    record_meta_id INT NOT NULL UNIQUE REFERENCES RecordMetadata (id),
    name           VARCHAR(100) NOT NULL,
    description    VARCHAR(255)
);

CREATE TABLE EmployeeCapacitation (
    id             INT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    employeeId     INT NOT NULL REFERENCES Employee (id),
    capacitationId INT NOT NULL REFERENCES Capacitation (id),
    record_meta_id INT NOT NULL UNIQUE REFERENCES RecordMetadata (id),
    is_pending     BOOLEAN NOT NULL DEFAULT TRUE,
    accreditedAt   TIMESTAMP NULL,
    expiresAt      TIMESTAMP NULL
);

-- ---------------------------------------------------------------
-- Incidents
-- ---------------------------------------------------------------

CREATE TABLE IncidentType (
    id          INT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    name        VARCHAR(100) NOT NULL,
    description VARCHAR(255)
);

CREATE TABLE Incident (
    id             INT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    record_meta_id INT NOT NULL UNIQUE REFERENCES RecordMetadata (id),
    type           INT NOT NULL REFERENCES IncidentType (id)
);

CREATE TABLE EmployeeIncident (
    id          INT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    incidentId  INT NOT NULL REFERENCES Incident (id),
    employeeId  INT NOT NULL REFERENCES Employee (id),
    description VARCHAR(255)
);

-- ---------------------------------------------------------------
-- Assistance
-- ---------------------------------------------------------------

CREATE TABLE AssistanceRecord (
    id             INT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    employee_id    INT NOT NULL REFERENCES Employee (id),
    record_meta_id INT NOT NULL UNIQUE REFERENCES RecordMetadata (id),
    status         assistance_status NOT NULL
);
