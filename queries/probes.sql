EXPLAIN (ANALYZE, BUFFERS) SELECT * FROM dds.sat_event WHERE event_on=date '2022-06-15';
EXPLAIN (ANALYZE, BUFFERS) SELECT effective_on,well_hk FROM dds.sat_status
WHERE code='idle' AND effective_on BETWEEN date '2022-06-01' AND date '2022-06-08';
EXPLAIN (ANALYZE, BUFFERS) SELECT count(*) FROM dds.sat_bore
WHERE completed_on BETWEEN date '2023-01-01' AND date '2023-03-31';
