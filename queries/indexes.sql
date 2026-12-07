\set ON_ERROR_STOP on
BEGIN;
DROP INDEX IF EXISTS dds.event_date_idx, dds.idle_date_well_idx, dds.bore_completed_brin;
ANALYZE dds.sat_event;
ANALYZE dds.sat_status;
ANALYZE dds.sat_bore;
\echo BEFORE
\ir probes.sql
CREATE INDEX event_date_idx ON dds.sat_event(event_on);
CREATE INDEX idle_date_well_idx ON dds.sat_status(effective_on,well_hk) WHERE code='idle';
CREATE INDEX bore_completed_brin ON dds.sat_bore USING brin(completed_on) WITH (pages_per_range=4);
\echo AFTER
\ir probes.sql
COMMIT;
