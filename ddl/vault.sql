CREATE SCHEMA dds;

-- ============================================================
-- ХАБЫ: только HK (суррогат), BK (бизнес-ключ) + метаданные
-- ============================================================
CREATE TABLE dds.hub_well (
    well_hk       char(32)     PRIMARY KEY,
    uwi           text         NOT NULL UNIQUE,
    load_ts       timestamptz  NOT NULL,
    record_source text         NOT NULL
);

CREATE TABLE dds.hub_field (
    field_hk      char(32)     PRIMARY KEY,
    field_id      integer      NOT NULL UNIQUE,
    load_ts       timestamptz  NOT NULL,
    record_source text         NOT NULL
);

CREATE TABLE dds.hub_pad (
    pad_hk        char(32)     PRIMARY KEY,
    field_code    integer      NOT NULL,
    pad_id        integer      NOT NULL,
    load_ts       timestamptz  NOT NULL,
    record_source text         NOT NULL,
    UNIQUE (field_code, pad_id)
);

CREATE TABLE dds.hub_bore (
    bore_hk       char(32)     PRIMARY KEY,
    uwi           text         NOT NULL,
    bore_no       integer      NOT NULL,
    load_ts       timestamptz  NOT NULL,
    record_source text         NOT NULL,
    UNIQUE (uwi, bore_no)
);

-- ============================================================
-- ЛИНКИ: FK на _hk, PK = композит
-- ============================================================
CREATE TABLE dds.link_well_field (
    well_hk       char(32)     NOT NULL REFERENCES dds.hub_well(well_hk),
    field_hk      char(32)     NOT NULL REFERENCES dds.hub_field(field_hk),
    load_ts       timestamptz  NOT NULL,
    record_source text         NOT NULL,
    PRIMARY KEY (well_hk, field_hk)
);
CREATE INDEX ON dds.link_well_field (field_hk);

CREATE TABLE dds.link_well_pad (
    well_hk       char(32)     NOT NULL REFERENCES dds.hub_well(well_hk),
    pad_hk        char(32)     NOT NULL REFERENCES dds.hub_pad(pad_hk),
    load_ts       timestamptz  NOT NULL,
    record_source text         NOT NULL,
    PRIMARY KEY (well_hk, pad_hk)
);
CREATE INDEX ON dds.link_well_pad (pad_hk);

CREATE TABLE dds.link_well_bore (
    well_hk       char(32)     NOT NULL REFERENCES dds.hub_well(well_hk),
    bore_hk       char(32)     NOT NULL REFERENCES dds.hub_bore(bore_hk),
    load_ts       timestamptz  NOT NULL,
    record_source text         NOT NULL,
    PRIMARY KEY (well_hk, bore_hk)
);
CREATE INDEX ON dds.link_well_bore (bore_hk);

CREATE TABLE dds.link_bore_branch (
    bore_hk       char(32)     NOT NULL REFERENCES dds.hub_bore(bore_hk),
    parent_hk     char(32)     NOT NULL REFERENCES dds.hub_bore(bore_hk),
    load_ts       timestamptz  NOT NULL,
    record_source text         NOT NULL,
    PRIMARY KEY (bore_hk, parent_hk),
    CHECK (bore_hk <> parent_hk)
);

-- ============================================================
-- СПРАВОЧНИКИ (статические — обосновано в README)
-- ============================================================
CREATE TABLE dds.status_kind  (code text PRIMARY KEY, label text NOT NULL UNIQUE);
CREATE TABLE dds.service_kind (code text PRIMARY KEY, label text NOT NULL UNIQUE);
CREATE TABLE dds.event_kind   (code text PRIMARY KEY, label text NOT NULL UNIQUE);

-- ============================================================
-- САТЕЛЛИТЫ: PK = (parent_hk, [business_date,] load_ts) + hashdiff
-- ============================================================
CREATE TABLE dds.sat_well (
    well_hk         char(32)     NOT NULL REFERENCES dds.hub_well(well_hk),
    load_ts         timestamptz  NOT NULL,
    record_source   text         NOT NULL,
    hashdiff        char(32)     NOT NULL,
    source_well_id  integer      NOT NULL,  -- см. раздел «дегенеративный атрибут»
    well_no         text         NOT NULL,
    latitude        numeric(8,5) NOT NULL,
    longitude       numeric(8,5) NOT NULL,
    design_purpose  text         NOT NULL,
    PRIMARY KEY (well_hk, load_ts)
);

CREATE TABLE dds.sat_field (
    field_hk        char(32)     NOT NULL REFERENCES dds.hub_field(field_hk),
    load_ts         timestamptz  NOT NULL,
    record_source   text         NOT NULL,
    hashdiff        char(32)     NOT NULL,
    name            text         NOT NULL,
    PRIMARY KEY (field_hk, load_ts)
);

CREATE TABLE dds.sat_pad (
    pad_hk          char(32)     NOT NULL REFERENCES dds.hub_pad(pad_hk),
    load_ts         timestamptz  NOT NULL,
    record_source   text         NOT NULL,
    hashdiff        char(32)     NOT NULL,
    name            text         NOT NULL,
    PRIMARY KEY (pad_hk, load_ts)
);

CREATE TABLE dds.sat_bore (
    bore_hk         char(32)     NOT NULL REFERENCES dds.hub_bore(bore_hk),
    load_ts         timestamptz  NOT NULL,
    record_source   text         NOT NULL,
    hashdiff        char(32)     NOT NULL,
    direction       text         NOT NULL,
    completed_on    date         NOT NULL,
    bottom_lat      numeric(8,5) NOT NULL,
    bottom_lon      numeric(8,5) NOT NULL,
    md_m            numeric(8,2) NOT NULL,
    tvd_m           numeric(8,2) NOT NULL,
    PRIMARY KEY (bore_hk, load_ts)
);

-- Multi-active: статус / характер / событие
CREATE TABLE dds.sat_status (
    well_hk         char(32)     NOT NULL REFERENCES dds.hub_well(well_hk),
    effective_on    date         NOT NULL,
    load_ts         timestamptz  NOT NULL,
    record_source   text         NOT NULL,
    hashdiff        char(32)     NOT NULL,
    code            text         NOT NULL REFERENCES dds.status_kind(code),
    PRIMARY KEY (well_hk, effective_on, load_ts)
);

CREATE TABLE dds.sat_service (
    well_hk         char(32)     NOT NULL REFERENCES dds.hub_well(well_hk),
    effective_on    date         NOT NULL,
    load_ts         timestamptz  NOT NULL,
    record_source   text         NOT NULL,
    hashdiff        char(32)     NOT NULL,
    code            text         NOT NULL REFERENCES dds.service_kind(code),
    PRIMARY KEY (well_hk, effective_on, load_ts)
);

CREATE TABLE dds.sat_event (
    well_hk         char(32)     NOT NULL REFERENCES dds.hub_well(well_hk),
    code            text         NOT NULL REFERENCES dds.event_kind(code),
    load_ts         timestamptz  NOT NULL,
    record_source   text         NOT NULL,
    hashdiff        char(32)     NOT NULL,
    event_on        date         NOT NULL,
    PRIMARY KEY (well_hk, code, load_ts)
);

-- Комментарии к хеш-ключам и метаданным
COMMENT ON COLUMN dds.hub_well.well_hk       IS 'MD5-хеш бизнес-ключа UWI; префикс ''well:'' разделяет пространства бизнес-ключей';
COMMENT ON COLUMN dds.hub_well.uwi           IS 'Уникальный идентификатор скважины в учебном реестре';
COMMENT ON COLUMN dds.hub_well.load_ts       IS 'Момент первой загрузки бизнес-ключа в Raw Vault';
COMMENT ON COLUMN dds.hub_well.record_source IS 'Источник, из которого впервые пришёл бизнес-ключ';

COMMENT ON COLUMN dds.hub_bore.bore_hk       IS 'MD5 от (UWI, bore_no); ствол — потомок скважины';
COMMENT ON COLUMN dds.hub_field.field_hk     IS 'MD5 от кода месторождения';
COMMENT ON COLUMN dds.hub_pad.pad_hk         IS 'MD5 от (field_code, pad_id); номер куста локален для месторождения';

COMMENT ON COLUMN dds.sat_well.hashdiff      IS 'MD5(jsonb_build_array(well_no, latitude, longitude, design_purpose)); новая версия пишется только при изменении';
COMMENT ON COLUMN dds.sat_well.source_well_id IS 'Дегенеративный атрибут: исходный integer id из src.well для обратной совместимости витрин (не бизнес-ключ)';
COMMENT ON COLUMN dds.sat_status.effective_on IS 'Первый день действия состояния по данным источника';
COMMENT ON COLUMN dds.sat_status.load_ts     IS 'Момент приёма версии в Raw Vault; различает основную запись и её исправления';
COMMENT ON COLUMN dds.sat_event.event_on     IS 'Дата наступления однократной паспортной вехи';


COMMENT ON TABLE dds.link_bore_branch IS 'Иерархия стволов: bore_hk → parent_hk. Линк append-only, иерархия считается неизменной по контракту';
COMMENT ON TABLE dds.link_well_pad    IS 'Связь скважина → куст. Non-historized: перенос между кустами вне рамок проекта';