-- 1. Паспорт и стволы, завершённые к отчётной дате.
SELECT w.uwi,w.well_no,w.field_name,w.pad_name,w.latitude,w.longitude,b.*
FROM dm.well w
LEFT JOIN LATERAL jsonb_to_recordset(w.bores) AS b(
    bore_no integer,parent_no integer,direction text,completed_on date,
    md_m numeric,tvd_m numeric,bottom_lat numeric,bottom_lon numeric
) ON b.completed_on<=date '2024-12-31'
WHERE w.uwi='EDU-000085'
  AND EXISTS (SELECT 1 FROM dds.sat_event e WHERE e.well_hk=w.well_hk
              AND e.code='spud' AND e.event_on<=date '2024-12-31'
              AND e.load_ts=(SELECT max(x.load_ts) FROM dds.sat_event x
                             WHERE (x.well_hk,x.code)=(e.well_hk,e.code)))
ORDER BY b.bore_no;

-- 2. Назначение, характер работы и состояние на произвольный день.
SELECT w.uwi,w.design_purpose,v.service_code,
       (SELECT s.code FROM dds.sat_status s WHERE s.well_hk=w.well_hk
        AND s.effective_on<=date '2024-12-31'
        ORDER BY s.effective_on DESC,s.load_ts DESC LIMIT 1) AS status_code
FROM dm.well w LEFT JOIN dm.well_version v ON w.well_id=v.well_id
  AND date '2024-12-31'>=v.valid_from AND date '2024-12-31'<v.valid_until
WHERE w.uwi='EDU-000085';

-- 3. Однократные вехи с учётом исправлений.
WITH events AS (
    SELECT DISTINCT ON (e.code) e.code,e.event_on
    FROM dds.sat_event e JOIN dds.hub_well h USING(well_hk)
    WHERE h.uwi='EDU-000023' ORDER BY e.code,e.load_ts DESC
)
SELECT k.label,e.event_on,e.event_on-lag(e.event_on) OVER (ORDER BY e.event_on,e.code) AS days_since_previous
FROM events e JOIN dds.event_kind k USING(code) ORDER BY e.event_on,e.code;

-- 4. Численность и доля действующих скважин по месторождению.
SELECT w.field_name,count(*) AS fund_count,count(*) FILTER (WHERE f.status_code='active') AS active_count,
       src.share_pct(count(*) FILTER (WHERE f.status_code='active'),count(*)) AS active_pct
FROM dm.fund f JOIN dm.well w USING(well_id)
WHERE f.as_of=date '2022-11-30' GROUP BY w.field_name ORDER BY w.field_name;

-- 5. Изменение состава действующего фонда.
WITH previous AS (SELECT well_id FROM dm.fund WHERE as_of=date '2022-10-31' AND status_code='active'),
current_month AS (SELECT well_id FROM dm.fund WHERE as_of=date '2022-11-30' AND status_code='active')
SELECT w.uwi,CASE WHEN p.well_id IS NULL THEN 'вошла' ELSE 'вышла' END AS movement
FROM previous p FULL JOIN current_month c USING(well_id)
JOIN dm.well w ON w.well_id=coalesce(p.well_id,c.well_id)
WHERE p.well_id IS NULL OR c.well_id IS NULL ORDER BY w.uwi;