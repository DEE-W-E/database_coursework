-- Одна партия на транзакцию. Время присваивается после получения блокировки.
SELECT pg_advisory_xact_lock(60406,1);
SELECT clock_timestamp() AS batch_ts \gset

INSERT INTO dds.hub_well (well_hk,uwi,load_ts,record_source)
SELECT md5('well:'||uwi),uwi,:'batch_ts','src.well' FROM src.well
ON CONFLICT (uwi) DO NOTHING;

INSERT INTO dds.hub_field (field_hk,field_id,load_ts,record_source)
SELECT md5('field:'||field_id),field_id,:'batch_ts','src.field' FROM src.field
ON CONFLICT (field_id) DO NOTHING;

INSERT INTO dds.hub_pad (pad_hk,field_code,pad_id,load_ts,record_source)
SELECT md5('pad:'||field_id||'|'||pad_id),field_id,pad_id,:'batch_ts','src.pad' FROM src.pad
ON CONFLICT (field_code,pad_id) DO NOTHING;

INSERT INTO dds.hub_bore (bore_hk,uwi,bore_no,load_ts,record_source)
SELECT md5('bore:'||uwi||'|'||bore_no),uwi,bore_no,:'batch_ts','src.bore' FROM src.bore JOIN src.well USING(well_id)
ON CONFLICT (uwi,bore_no) DO NOTHING;

INSERT INTO dds.link_well_field (well_hk,field_hk,load_ts,record_source)
SELECT h.well_hk,f.field_hk,:'batch_ts','src.well' FROM src.well n JOIN dds.hub_well h USING(uwi) JOIN dds.hub_field f USING(field_id)
ON CONFLICT DO NOTHING;

INSERT INTO dds.link_well_pad (well_hk,pad_hk,load_ts,record_source)
SELECT h.well_hk,p.pad_hk,:'batch_ts','src.well' FROM src.well n JOIN dds.hub_well h USING(uwi)
JOIN dds.hub_pad p ON (p.field_code,p.pad_id)=(n.field_id,n.pad_id)
ON CONFLICT DO NOTHING;

INSERT INTO dds.link_well_bore (well_hk,bore_hk,load_ts,record_source)
SELECT h.well_hk,b.bore_hk,:'batch_ts','src.bore' FROM dds.hub_well h JOIN dds.hub_bore b USING(uwi)
ON CONFLICT DO NOTHING;

INSERT INTO dds.link_bore_branch (bore_hk,parent_hk,load_ts,record_source)
SELECT b.bore_hk,p.bore_hk,:'batch_ts','src.bore' FROM src.bore n JOIN src.well w USING(well_id)
JOIN dds.hub_bore b ON (b.uwi,b.bore_no)=(w.uwi,n.bore_no)
JOIN dds.hub_bore p ON (p.uwi,p.bore_no)=(w.uwi,n.parent_no)
ON CONFLICT DO NOTHING;

INSERT INTO dds.status_kind SELECT * FROM src.status_kind ON CONFLICT (code) DO NOTHING;
INSERT INTO dds.service_kind SELECT * FROM src.service_kind ON CONFLICT (code) DO NOTHING;
INSERT INTO dds.event_kind SELECT * FROM src.event_kind ON CONFLICT (code) DO NOTHING;

WITH incoming AS (
    SELECT f.field_hk,n.name,
           md5(jsonb_build_array(n.name)::text) AS hashdiff
    FROM src.field n JOIN dds.hub_field f USING(field_id)
)
INSERT INTO dds.sat_field (field_hk,load_ts,record_source,hashdiff,name)
SELECT i.field_hk,:'batch_ts','src.field',i.hashdiff,i.name
FROM incoming i
LEFT JOIN LATERAL (
    SELECT s.hashdiff FROM dds.sat_field s
    WHERE s.field_hk=i.field_hk
    ORDER BY s.load_ts DESC LIMIT 1
) previous ON true
WHERE i.hashdiff IS DISTINCT FROM previous.hashdiff;

WITH incoming AS (
    SELECT p.pad_hk,n.name,
           md5(jsonb_build_array(n.name)::text) AS hashdiff
    FROM src.pad n JOIN dds.hub_pad p ON (p.field_code,p.pad_id)=(n.field_id,n.pad_id)
)
INSERT INTO dds.sat_pad (pad_hk,load_ts,record_source,hashdiff,name)
SELECT i.pad_hk,:'batch_ts','src.pad',i.hashdiff,i.name
FROM incoming i
LEFT JOIN LATERAL (
    SELECT s.hashdiff FROM dds.sat_pad s
    WHERE s.pad_hk=i.pad_hk
    ORDER BY s.load_ts DESC LIMIT 1
) previous ON true
WHERE i.hashdiff IS DISTINCT FROM previous.hashdiff;

WITH incoming AS (
    SELECT h.well_hk,n.well_id AS source_well_id,n.well_no,n.latitude,n.longitude,n.design_purpose,
           md5(jsonb_build_array(n.well_no,n.latitude,n.longitude,n.design_purpose)::text) AS hashdiff
    FROM src.well n JOIN dds.hub_well h USING(uwi)
)
INSERT INTO dds.sat_well (well_hk,load_ts,record_source,hashdiff,source_well_id,well_no,latitude,longitude,design_purpose)
SELECT i.well_hk,:'batch_ts','src.well',i.hashdiff,i.source_well_id,i.well_no,i.latitude,i.longitude,i.design_purpose
FROM incoming i
LEFT JOIN LATERAL (
    SELECT s.hashdiff,s.source_well_id FROM dds.sat_well s
    WHERE s.well_hk=i.well_hk
    ORDER BY s.load_ts DESC LIMIT 1
) previous ON true
WHERE i.hashdiff IS DISTINCT FROM previous.hashdiff OR i.source_well_id IS DISTINCT FROM previous.source_well_id;

WITH incoming AS (
    SELECT b.bore_hk,n.direction,n.completed_on,n.bottom_lat,n.bottom_lon,n.md_m,n.tvd_m,
           md5(jsonb_build_array(n.direction,n.completed_on,n.bottom_lat,n.bottom_lon,n.md_m,n.tvd_m)::text) AS hashdiff
    FROM src.bore n JOIN src.well w USING(well_id)
    JOIN dds.hub_bore b ON (b.uwi,b.bore_no)=(w.uwi,n.bore_no)
)
INSERT INTO dds.sat_bore (bore_hk,load_ts,record_source,hashdiff,direction,completed_on,bottom_lat,bottom_lon,md_m,tvd_m)
SELECT i.bore_hk,:'batch_ts','src.bore',i.hashdiff,i.direction,i.completed_on,i.bottom_lat,i.bottom_lon,i.md_m,i.tvd_m
FROM incoming i
LEFT JOIN LATERAL (
    SELECT s.hashdiff FROM dds.sat_bore s
    WHERE s.bore_hk=i.bore_hk
    ORDER BY s.load_ts DESC LIMIT 1
) previous ON true
WHERE i.hashdiff IS DISTINCT FROM previous.hashdiff
ORDER BY i.completed_on;

WITH incoming AS (
    SELECT h.well_hk,n.effective_on,n.code,
           md5(jsonb_build_array(n.code)::text) AS hashdiff
    FROM src.status_change n JOIN src.well w USING(well_id)
    JOIN dds.hub_well h ON h.uwi=w.uwi
)
INSERT INTO dds.sat_status (well_hk,effective_on,load_ts,record_source,hashdiff,code)
SELECT i.well_hk,i.effective_on,:'batch_ts','src.status_change',i.hashdiff,i.code
FROM incoming i
LEFT JOIN LATERAL (
    SELECT s.hashdiff FROM dds.sat_status s
    WHERE s.well_hk=i.well_hk AND s.effective_on=i.effective_on
    ORDER BY s.load_ts DESC LIMIT 1
) previous ON true
WHERE i.hashdiff IS DISTINCT FROM previous.hashdiff;

WITH incoming AS (
    SELECT h.well_hk,n.effective_on,n.code,
           md5(jsonb_build_array(n.code)::text) AS hashdiff
    FROM src.service_change n JOIN src.well w USING(well_id)
    JOIN dds.hub_well h ON h.uwi=w.uwi
)
INSERT INTO dds.sat_service (well_hk,effective_on,load_ts,record_source,hashdiff,code)
SELECT i.well_hk,i.effective_on,:'batch_ts','src.service_change',i.hashdiff,i.code
FROM incoming i
LEFT JOIN LATERAL (
    SELECT s.hashdiff FROM dds.sat_service s
    WHERE s.well_hk=i.well_hk AND s.effective_on=i.effective_on
    ORDER BY s.load_ts DESC LIMIT 1
) previous ON true
WHERE i.hashdiff IS DISTINCT FROM previous.hashdiff;

WITH incoming AS (
    SELECT h.well_hk,n.code,n.event_on,
           md5(jsonb_build_array(n.event_on)::text) AS hashdiff
    FROM src.well_event n JOIN src.well w USING(well_id)
    JOIN dds.hub_well h ON h.uwi=w.uwi
)
INSERT INTO dds.sat_event (well_hk,code,load_ts,record_source,hashdiff,event_on)
SELECT i.well_hk,i.code,:'batch_ts','src.well_event',i.hashdiff,i.event_on
FROM incoming i
LEFT JOIN LATERAL (
    SELECT s.hashdiff FROM dds.sat_event s
    WHERE s.well_hk=i.well_hk AND s.code=i.code
    ORDER BY s.load_ts DESC LIMIT 1
) previous ON true
WHERE i.hashdiff IS DISTINCT FROM previous.hashdiff;
