-- ---------------------------------------------------------------
-- RF-06, RF-11, RF-14: incidents.
--
-- Added to Incident:
--   occurred_at   when it happened (the device time for offline records).
--   subsidiary_id where it happened. A snapshot of the registering employee's
--                 subsidiary, filled by a trigger when omitted, so reports by site stay
--                 correct if the coordinator is transferred later.
--   description   what happened. EmployeeIncident.description stays per person.
--   client_uuid   same idempotency key as AssistanceRecord.
-- ---------------------------------------------------------------
BEGIN;

-- Shared by Incident and Capacitation: both have record_meta_id and subsidiary_id.
CREATE FUNCTION fill_subsidiary_from_creator() RETURNS TRIGGER AS $$
BEGIN
    IF NEW.subsidiary_id IS NULL THEN
        SELECT e.subsidiary_id INTO NEW.subsidiary_id
        FROM RecordMetadata m JOIN Employee e ON e.id = m.created_by
        WHERE m.id = NEW.record_meta_id;
    END IF;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

ALTER TABLE Incident
    ADD COLUMN subsidiary_id INT REFERENCES Subsidiary (uniqueId),
    ADD COLUMN occurred_at   TIMESTAMPTZ,
    ADD COLUMN description   VARCHAR(500),
    ADD COLUMN client_uuid   UUID;

UPDATE Incident i
SET subsidiary_id = e.subsidiary_id,
    occurred_at   = m.created_at
FROM RecordMetadata m
JOIN Employee e ON e.id = m.created_by
WHERE m.id = i.record_meta_id;

ALTER TABLE Incident
    ALTER COLUMN subsidiary_id SET NOT NULL,
    ALTER COLUMN occurred_at   SET NOT NULL,
    ALTER COLUMN occurred_at   SET DEFAULT CURRENT_TIMESTAMP;

CREATE TRIGGER trg_incident_subsidiary
    BEFORE INSERT ON Incident
    FOR EACH ROW EXECUTE FUNCTION fill_subsidiary_from_creator();

CREATE UNIQUE INDEX ux_incident_client_uuid
    ON Incident (client_uuid) WHERE client_uuid IS NOT NULL;

-- A person appears once per incident.
ALTER TABLE EmployeeIncident
    ADD CONSTRAINT uq_employee_incident UNIQUE (incidentId, employeeId);

-- Reference data. Absences and late arrivals are attendance statuses, not incidents.
ALTER TABLE IncidentType ADD CONSTRAINT uq_incident_type_name UNIQUE (name);

INSERT INTO IncidentType (name, description) VALUES
    ('Shift incident', 'Problem during a shift: handover, coverage or schedule'),
    ('Safety',         'Accident, injury or safety risk'),
    ('Conduct',        'Behaviour of a staff member'),
    ('Other',          'Anything that does not fit another type');

COMMIT;
