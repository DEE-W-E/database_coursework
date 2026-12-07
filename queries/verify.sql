DO $$
BEGIN
    IF EXISTS (
        SELECT 1 FROM pg_class c JOIN pg_namespace n ON n.oid=c.relnamespace
        WHERE n.nspname='dm' AND c.relkind<>'v'
    ) OR EXISTS (
        SELECT 1 FROM information_schema.view_table_usage u
        JOIN information_schema.views v ON (v.table_schema,v.table_name)=(u.table_schema,u.table_name)
        WHERE u.view_schema='dm'
    ) THEN RAISE EXCEPTION 'DM должен состоять из представлений над физическими таблицами'; END IF;
    IF EXISTS (SELECT 1 FROM dds.hub_well WHERE well_hk<>md5('well:'||uwi)) OR
       EXISTS (SELECT 1 FROM dds.sat_well WHERE hashdiff<>md5(jsonb_build_array(
                  well_no,latitude,longitude,design_purpose)::text))
    THEN RAISE EXCEPTION 'Ошибка HK или hashdiff'; END IF;
    IF (SELECT count(*) FROM dds.sat_event)<1000 THEN RAISE EXCEPTION 'Слишком мало вех'; END IF;
    IF src.share_pct(NULL,10) IS NOT NULL OR src.share_pct(0,0) IS NOT NULL OR
       src.share_pct(1,4) IS DISTINCT FROM 25 THEN RAISE EXCEPTION 'Ошибка доли'; END IF;
    IF EXISTS (SELECT well_hk FROM dds.link_well_field GROUP BY 1 HAVING count(*)>1)
       OR EXISTS (SELECT well_hk FROM dds.link_well_pad GROUP BY 1 HAVING count(*)>1)
       OR EXISTS (SELECT well_id FROM dm.well GROUP BY 1 HAVING count(*)>1)
    THEN RAISE EXCEPTION 'Нарушена однозначность паспорта'; END IF;
    IF EXISTS (
        WITH dates AS (
            SELECT (m+interval '1 month - 1 day')::date AS as_of
            FROM generate_series(timestamp '2018-01-01',timestamp '2025-12-01',interval '1 month') m
        ), expected AS (
            SELECT d.as_of,e.well_id,
              (SELECT max(c.effective_on) FROM src.service_change c
               WHERE c.well_id=e.well_id AND c.effective_on<=d.as_of) AS version_from,
              (SELECT c.code FROM src.status_change c WHERE c.well_id=e.well_id AND c.effective_on<=d.as_of
               ORDER BY c.effective_on DESC LIMIT 1) AS status_code
            FROM src.well_event e JOIN dates d ON e.event_on<=d.as_of
            WHERE e.code='commission' AND NOT EXISTS (SELECT 1 FROM src.well_event x
              WHERE x.well_id=e.well_id AND x.code='closure' AND x.event_on<=d.as_of)
        ), actual AS MATERIALIZED (SELECT * FROM dm.fund)
        (SELECT * FROM expected EXCEPT ALL SELECT * FROM actual)
        UNION ALL (SELECT * FROM actual EXCEPT ALL SELECT * FROM expected)
    ) THEN RAISE EXCEPTION 'Месячный фонд расходится с источником'; END IF;
END;
$$;
SELECT src.share_pct(3,4) AS normal,src.share_pct(0,0) AS empty_fund,
       src.share_pct(NULL,10) AS missing_input;
