CREATE SCHEMA src;
CREATE SCHEMA dm;
CREATE TABLE src.field (field_id integer PRIMARY KEY, name text NOT NULL UNIQUE);
CREATE TABLE src.pad (
    field_id integer REFERENCES src.field,
    pad_id integer CHECK (pad_id > 0),
    name text NOT NULL,
    PRIMARY KEY (field_id,pad_id), UNIQUE (field_id,name)
);
CREATE TABLE src.well (
    well_id integer PRIMARY KEY, uwi text NOT NULL UNIQUE, well_no text NOT NULL,
    field_id integer NOT NULL REFERENCES src.field, pad_id integer,
    latitude numeric(8,5) NOT NULL CHECK (latitude BETWEEN -90 AND 90),
    longitude numeric(8,5) NOT NULL CHECK (longitude BETWEEN -180 AND 180),
    design_purpose text NOT NULL CHECK (design_purpose IN ('добыча','нагнетание')),
    UNIQUE (field_id,well_no),
    FOREIGN KEY (field_id,pad_id) REFERENCES src.pad
);
CREATE TABLE src.bore (
    well_id integer REFERENCES src.well,
    bore_no integer CHECK (bore_no>0), parent_no integer,
    direction text NOT NULL CHECK (direction IN ('вертикальный','наклонный','горизонтальный')),
    completed_on date NOT NULL,
    bottom_lat numeric(8,5) NOT NULL CHECK (bottom_lat BETWEEN -90 AND 90),
    bottom_lon numeric(8,5) NOT NULL CHECK (bottom_lon BETWEEN -180 AND 180),
    md_m numeric(8,2) NOT NULL CHECK (md_m>0),
    tvd_m numeric(8,2) NOT NULL CHECK (tvd_m BETWEEN 0 AND md_m),
    PRIMARY KEY (well_id,bore_no),
    CHECK ((bore_no=1 AND parent_no IS NULL) OR (parent_no IS NOT NULL AND parent_no<bore_no)),
    FOREIGN KEY (well_id,parent_no) REFERENCES src.bore
);
CREATE TABLE src.status_kind (code text PRIMARY KEY, label text NOT NULL UNIQUE);
CREATE TABLE src.service_kind (code text PRIMARY KEY, label text NOT NULL UNIQUE);
CREATE TABLE src.event_kind (code text PRIMARY KEY, label text NOT NULL UNIQUE);
CREATE TABLE src.status_change (
    well_id integer REFERENCES src.well, effective_on date, code text NOT NULL REFERENCES src.status_kind,
    PRIMARY KEY (well_id,effective_on)
);
CREATE TABLE src.service_change (
    well_id integer REFERENCES src.well, effective_on date, code text NOT NULL REFERENCES src.service_kind,
    PRIMARY KEY (well_id,effective_on)
);
CREATE TABLE src.well_event (
    well_id integer REFERENCES src.well, code text REFERENCES src.event_kind, event_on date NOT NULL,
    PRIMARY KEY (well_id,code)
);
COMMENT ON COLUMN src.well.uwi IS 'Уникальный идентификатор скважины в учебном реестре';
COMMENT ON COLUMN src.well.latitude IS 'Широта общего устья в градусах WGS 84';
COMMENT ON COLUMN src.well.longitude IS 'Долгота общего устья в градусах WGS 84';
COMMENT ON COLUMN src.bore.md_m IS 'Длина по оси ствола до забоя, м';
COMMENT ON COLUMN src.bore.tvd_m IS 'Вертикальная глубина от той же точки отсчёта, м';
COMMENT ON COLUMN src.bore.parent_no IS 'Номер родительского ствола этой скважины';
COMMENT ON COLUMN src.status_change.effective_on IS 'Первый день действия состояния, включительно';
COMMENT ON COLUMN src.service_change.effective_on IS 'Первый день действия характера работы, включительно';
COMMENT ON COLUMN src.well_event.event_on IS 'Дата однократной паспортной вехи';
COMMENT ON COLUMN src.well.design_purpose IS 'Проектное назначение при создании паспорта';
COMMENT ON COLUMN src.pad.pad_id IS 'Номер куста в пределах месторождения';
COMMENT ON COLUMN src.bore.completed_on IS 'Дата окончания строительства данного ствола';
COMMENT ON COLUMN src.bore.bottom_lat IS 'Широта забоя в градусах WGS 84';
COMMENT ON COLUMN src.bore.bottom_lon IS 'Долгота забоя в градусах WGS 84';
CREATE FUNCTION src.share_pct(part_count bigint,total_count bigint)
RETURNS numeric LANGUAGE plpgsql IMMUTABLE STRICT AS $$
BEGIN
    IF total_count=0 THEN RETURN NULL; END IF;
    RETURN round(100.0*part_count/total_count,2);
END;
$$;
