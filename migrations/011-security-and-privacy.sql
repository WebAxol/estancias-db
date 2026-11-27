-- ---------------------------------------------------------------
-- RNF-05, RNF-10, RNF-11: security and personal data protection (LFPDPPP).
--
-- RevokedToken  logout used an in-memory cache, so a restart or a second API instance
--               made revoked tokens valid again. The API reads and writes this table.
--               Rows can be deleted once expires_at has passed.
-- PrivacyNoticeAcceptance  which version of the privacy notice each employee accepted
--               and when.
-- ArcoRequest   requests to exercise ARCO rights (Access, Rectification, Cancellation,
--               Opposition) by the data subject.
-- ---------------------------------------------------------------
BEGIN;

CREATE TABLE RevokedToken (
    jti         VARCHAR(64) PRIMARY KEY,
    employee_id INT NOT NULL REFERENCES Employee (id),
    revoked_at  TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    expires_at  TIMESTAMPTZ NOT NULL
);
CREATE INDEX ix_revoked_token_expires_at ON RevokedToken (expires_at);

CREATE TABLE PrivacyNoticeAcceptance (
    id             INT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    employee_id    INT NOT NULL REFERENCES Employee (id),
    notice_version VARCHAR(20) NOT NULL,
    accepted_at    TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    UNIQUE (employee_id, notice_version)
);

CREATE TYPE arco_request_type   AS ENUM ('ACCESS', 'RECTIFICATION', 'CANCELLATION', 'OPPOSITION');
CREATE TYPE arco_request_status AS ENUM ('OPEN', 'IN_PROGRESS', 'RESOLVED', 'REJECTED');

CREATE TABLE ArcoRequest (
    id              INT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    employee_id     INT NOT NULL REFERENCES Employee (id),
    request_type    arco_request_type NOT NULL,
    status          arco_request_status NOT NULL DEFAULT 'OPEN',
    description     VARCHAR(1000),
    requested_at    TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    resolved_at     TIMESTAMPTZ,
    resolved_by     INT REFERENCES Employee (id),
    resolution_note VARCHAR(1000),
    CONSTRAINT ck_arco_resolution CHECK (
        (status IN ('RESOLVED', 'REJECTED')) = (resolved_at IS NOT NULL)
    )
);

COMMIT;
