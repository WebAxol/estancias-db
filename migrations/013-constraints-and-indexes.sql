-- ---------------------------------------------------------------
-- Remaining integrity rules and indexes.
-- 001-init.sql created no index besides primary keys and unique constraints, so every
-- lookup by site, room, employee or day was a full scan. These indexes serve the
-- consolidated dashboard and reports over 60+ sites (RNF-08, RNF-02).
-- ---------------------------------------------------------------
BEGIN;

-- Integrity
ALTER TABLE Room
    ADD CONSTRAINT ck_room_required_personal CHECK (required_personal >= 0),
    ADD CONSTRAINT uq_room_name_per_subsidiary UNIQUE (subsidiary_id, name);
ALTER TABLE Subsidiary ADD CONSTRAINT uq_subsidiary_name UNIQUE (name);
ALTER TABLE ScheduleDay ADD CONSTRAINT ck_schedule_day_times CHECK (exit_time > entry_time);

-- Employee
CREATE INDEX ix_employee_subsidiary ON Employee (subsidiary_id);
CREATE INDEX ix_employee_room       ON Employee (room_id);
CREATE INDEX ix_employee_role       ON Employee (roleId);
CREATE INDEX ix_employee_schedule   ON Employee (schedule_id);
CREATE INDEX ix_employee_change_employee ON EmployeeChange (employee_id);
CREATE INDEX ix_employee_change_report
    ON EmployeeChange (to_subsidiary_id, effective_date) WHERE change_type = 'HIRED';
CREATE INDEX ix_employee_change_report_exit
    ON EmployeeChange (from_subsidiary_id, effective_date) WHERE change_type = 'TERMINATED';

-- Attendance. The unique indexes of 007 already cover (employee_id, work_date).
CREATE INDEX ix_assistance_room_day ON AssistanceRecord (room_id, work_date);
CREATE INDEX ix_assistance_day      ON AssistanceRecord (work_date, status);

-- Audit: "who registered what" (RF-09, RF-14)
CREATE INDEX ix_record_metadata_created_by ON RecordMetadata (created_by, created_at);

-- Incidents
CREATE INDEX ix_incident_subsidiary ON Incident (subsidiary_id, occurred_at);
CREATE INDEX ix_employee_incident_employee ON EmployeeIncident (employeeId);

-- Capacitations
CREATE INDEX ix_capacitation_subsidiary ON Capacitation (subsidiary_id);
CREATE INDEX ix_employee_capacitation_employee ON EmployeeCapacitation (employeeId);
CREATE INDEX ix_employee_capacitation_capacitation ON EmployeeCapacitation (capacitationId);

-- Other
CREATE INDEX ix_arco_request_status ON ArcoRequest (status, requested_at);

COMMIT;
