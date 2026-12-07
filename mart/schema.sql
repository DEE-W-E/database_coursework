CREATE VIEW dm.fund AS
 WITH calendar AS (
         SELECT (((date_trunc('month'::text, d.d) + '1 mon'::interval) - '1 day'::interval))::date AS as_of
           FROM generate_series('2018-01-01 00:00:00'::timestamp without time zone, '2025-12-01 00:00:00'::timestamp without time zone, '1 mon'::interval) d(d)
        ), events AS (
         SELECT DISTINCT ON (sat_event.well_hk, sat_event.code) sat_event.well_hk,
            sat_event.code,
            sat_event.event_on
           FROM dds.sat_event
          ORDER BY sat_event.well_hk, sat_event.code, sat_event.load_ts DESC
        ), commission AS (
         SELECT events.well_hk,
            events.event_on
           FROM events
          WHERE (events.code = 'commission'::text)
        ), closure AS (
         SELECT events.well_hk,
            events.event_on
           FROM events
          WHERE (events.code = 'closure'::text)
        ), in_fund AS (
         SELECT c.as_of,
            cm.well_hk
           FROM (calendar c
             JOIN commission cm ON ((cm.event_on <= c.as_of)))
          WHERE (NOT (EXISTS ( SELECT 1
                   FROM closure cl
                  WHERE ((cl.well_hk = cm.well_hk) AND (cl.event_on <= c.as_of)))))
        ), status_latest AS (
         SELECT DISTINCT ON (sat_status.well_hk, sat_status.effective_on) sat_status.well_hk,
            sat_status.effective_on,
            sat_status.code
           FROM dds.sat_status
          ORDER BY sat_status.well_hk, sat_status.effective_on, sat_status.load_ts DESC
        ), service_latest AS (
         SELECT DISTINCT ON (sat_service.well_hk, sat_service.effective_on) sat_service.well_hk,
            sat_service.effective_on,
            sat_service.code
           FROM dds.sat_service
          ORDER BY sat_service.well_hk, sat_service.effective_on, sat_service.load_ts DESC
        ), wkm AS (
         SELECT DISTINCT ON (sat_well.well_hk) sat_well.well_hk,
            sat_well.source_well_id AS well_id
           FROM dds.sat_well
          ORDER BY sat_well.well_hk, sat_well.load_ts DESC
        ), fund_with_keys AS (
         SELECT f_1.as_of,
            f_1.well_hk,
            wkm.well_id
           FROM (in_fund f_1
             JOIN wkm ON ((wkm.well_hk = f_1.well_hk)))
        )
 SELECT f.as_of,
    f.well_id,
    sv.effective_on AS version_from,
    st.code AS status_code
   FROM ((fund_with_keys f
     LEFT JOIN LATERAL ( SELECT sl.effective_on
           FROM service_latest sl
          WHERE ((sl.well_hk = f.well_hk) AND (sl.effective_on <= f.as_of))
          ORDER BY sl.effective_on DESC
         LIMIT 1) sv ON (true))
     LEFT JOIN LATERAL ( SELECT sl.code
           FROM status_latest sl
          WHERE ((sl.well_hk = f.well_hk) AND (sl.effective_on <= f.as_of))
          ORDER BY sl.effective_on DESC
         LIMIT 1) st ON (true));

CREATE VIEW dm.well AS
 WITH base AS (
         SELECT hw.well_hk,
            sw.source_well_id AS well_id,
            hw.uwi,
            sw.well_no,
            sw.latitude,
            sw.longitude,
            sw.design_purpose,
            hf.field_id,
            sf.name AS field_name,
            hp.pad_id,
            sp.name AS pad_name
           FROM (((((((dds.hub_well hw
             JOIN dds.link_well_field lf ON ((lf.well_hk = hw.well_hk)))
             JOIN dds.hub_field hf ON ((hf.field_hk = lf.field_hk)))
             JOIN LATERAL ( SELECT sat_well.source_well_id,
                    sat_well.well_no,
                    sat_well.latitude,
                    sat_well.longitude,
                    sat_well.design_purpose
                   FROM dds.sat_well
                  WHERE (sat_well.well_hk = hw.well_hk)
                  ORDER BY sat_well.load_ts DESC
                 LIMIT 1) sw ON (true))
             JOIN LATERAL ( SELECT sat_field.name
                   FROM dds.sat_field
                  WHERE (sat_field.field_hk = hf.field_hk)
                  ORDER BY sat_field.load_ts DESC
                 LIMIT 1) sf ON (true))
             LEFT JOIN dds.link_well_pad lp ON ((lp.well_hk = hw.well_hk)))
             LEFT JOIN dds.hub_pad hp ON ((hp.pad_hk = lp.pad_hk)))
             LEFT JOIN LATERAL ( SELECT sat_pad.name
                   FROM dds.sat_pad
                  WHERE (sat_pad.pad_hk = hp.pad_hk)
                  ORDER BY sat_pad.load_ts DESC
                 LIMIT 1) sp ON (true))
        ), bores AS (
         SELECT lw.well_hk,
            jsonb_agg(jsonb_build_object('bore_no', hb.bore_no, 'parent_no', hpb.bore_no, 'direction', sb.direction, 'completed_on', sb.completed_on, 'md_m', sb.md_m, 'tvd_m', sb.tvd_m, 'bottom_lat', sb.bottom_lat, 'bottom_lon', sb.bottom_lon) ORDER BY hb.bore_no) AS bores_json
           FROM ((((dds.link_well_bore lw
             JOIN dds.hub_bore hb ON ((hb.bore_hk = lw.bore_hk)))
             LEFT JOIN dds.link_bore_branch bb ON ((bb.bore_hk = hb.bore_hk)))
             LEFT JOIN dds.hub_bore hpb ON ((hpb.bore_hk = bb.parent_hk)))
             JOIN LATERAL ( SELECT sat_bore.direction,
                    sat_bore.completed_on,
                    sat_bore.md_m,
                    sat_bore.tvd_m,
                    sat_bore.bottom_lat,
                    sat_bore.bottom_lon
                   FROM dds.sat_bore
                  WHERE (sat_bore.bore_hk = hb.bore_hk)
                  ORDER BY sat_bore.load_ts DESC
                 LIMIT 1) sb ON (true))
          GROUP BY lw.well_hk
        )
 SELECT b.well_hk,
    b.well_id,
    b.uwi,
    b.well_no,
    b.latitude,
    b.longitude,
    b.design_purpose,
    b.field_id,
    b.field_name,
    b.pad_id,
    b.pad_name,
    COALESCE(br.bores_json, '[]'::jsonb) AS bores
   FROM (base b
     LEFT JOIN bores br USING (well_hk));

CREATE VIEW dm.well_version AS
 WITH well_field AS (
         SELECT DISTINCT ON (hw.well_hk) hw.well_hk,
            sw.source_well_id AS well_id,
            hf.field_id,
            sf.name AS field_name
           FROM ((((dds.hub_well hw
             JOIN dds.link_well_field lf ON ((lf.well_hk = hw.well_hk)))
             JOIN dds.hub_field hf ON ((hf.field_hk = lf.field_hk)))
             JOIN LATERAL ( SELECT sat_well.source_well_id
                   FROM dds.sat_well
                  WHERE (sat_well.well_hk = hw.well_hk)
                  ORDER BY sat_well.load_ts DESC
                 LIMIT 1) sw ON (true))
             JOIN LATERAL ( SELECT sat_field.name
                   FROM dds.sat_field
                  WHERE (sat_field.field_hk = hf.field_hk)
                  ORDER BY sat_field.load_ts DESC
                 LIMIT 1) sf ON (true))
        ), service_latest AS (
         SELECT DISTINCT ON (sat_service.well_hk, sat_service.effective_on) sat_service.well_hk,
            sat_service.effective_on,
            sat_service.code
           FROM dds.sat_service
          ORDER BY sat_service.well_hk, sat_service.effective_on, sat_service.load_ts DESC
        ), versioned AS (
         SELECT sl.well_hk,
            sl.effective_on AS valid_from,
            COALESCE(lead(sl.effective_on) OVER (PARTITION BY sl.well_hk ORDER BY sl.effective_on), 'infinity'::date) AS valid_until,
            sl.code AS service_code
           FROM service_latest sl
        )
 SELECT wf.well_id,
    wf.field_id,
    wf.field_name,
    v.valid_from,
    v.valid_until,
    v.service_code
   FROM (versioned v
     JOIN well_field wf USING (well_hk));
