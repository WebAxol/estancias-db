-- ---------------------------------------------------------------
-- Subsidiary location: latitude and longitude in decimal degrees (WGS 84).
-- Both are NULL or both are set. The Null subsidiary (id 0) keeps NULL.
-- ---------------------------------------------------------------
BEGIN;
ALTER TABLE Subsidiary
    ADD COLUMN latitude  DOUBLE PRECISION,
    ADD COLUMN longitude DOUBLE PRECISION,
    ADD CONSTRAINT ck_subsidiary_coordinates CHECK (
        (latitude IS NULL AND longitude IS NULL)
        OR (latitude BETWEEN -90 AND 90 AND longitude BETWEEN -180 AND 180)
    );
COMMIT;
