\set ON_ERROR_STOP on
BEGIN;
CREATE TEMP TABLE vault_counts ON COMMIT DROP AS
SELECT count(*) AS status_rows FROM dds.sat_status;
\ir ../data/load_vault.sql

DO $$
BEGIN
    IF (SELECT count(*) FROM dds.sat_status)<>(SELECT status_rows FROM vault_counts)
    THEN RAISE EXCEPTION 'Повтор загрузки добавил дубликаты'; END IF;
END;
$$;

UPDATE src.status_change s SET code='idle'
FROM src.well w
WHERE s.well_id=w.well_id AND w.uwi='EDU-000085' AND s.effective_on=date '2021-11-24';
\ir ../data/load_vault.sql

DO $$
BEGIN
    IF (SELECT count(*) FROM dds.sat_status s JOIN dds.hub_well h USING(well_hk)
        WHERE h.uwi='EDU-000085' AND s.effective_on=date '2021-11-24')<>2
    THEN RAISE EXCEPTION 'Исправление должно сохранить обе загруженные версии'; END IF;
    IF (SELECT f.status_code FROM dm.fund f JOIN src.well h USING(well_id)
        WHERE h.uwi='EDU-000085' AND f.as_of=date '2022-10-31') IS DISTINCT FROM 'idle'
    THEN RAISE EXCEPTION 'Исправление не отразилось в представлении'; END IF;
END;
$$;
ROLLBACK;
