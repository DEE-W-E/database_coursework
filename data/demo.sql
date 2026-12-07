INSERT INTO src.field SELECT i,'Учебное месторождение '||i FROM generate_series(1,8) i;
INSERT INTO src.pad SELECT f,p,'Куст '||p FROM generate_series(1,8) f CROSS JOIN generate_series(1,20) p;
INSERT INTO src.status_kind VALUES ('active','Действующая'), ('idle','Бездействующая'), ('closed','Ликвидированная');
INSERT INTO src.service_kind VALUES ('prod','Добывающая'), ('inj','Нагнетательная');
INSERT INTO src.event_kind VALUES ('spud','Начало бурения'), ('commission','Ввод в эксплуатацию'), ('closure','Ликвидация');
CREATE TEMP TABLE demo ON COMMIT DROP AS
SELECT i,date '2018-01-01'+((i*271)%1801) AS start_on,i%17=0 AS converts,i%23=0 AS closes
FROM generate_series(1,4000) i;
INSERT INTO src.well
SELECT i,'EDU-'||lpad(i::text,6,'0'),i::text,1+(i-1)%8,
       CASE WHEN i%19<>0 THEN 1+((i-1)/8)%20 END,
       60+(i%113)*0.0007,72+(i%181)*0.0009,CASE WHEN i%7=0 THEN 'нагнетание' ELSE 'добыча' END
FROM demo;
INSERT INTO src.well_event
SELECT i,'commission',start_on FROM demo UNION ALL
SELECT i,'spud',start_on-70-(i%30) FROM demo UNION ALL
SELECT i,'closure',start_on+960 FROM demo WHERE closes;
INSERT INTO src.bore
SELECT i,n,CASE WHEN n=2 THEN 1 END,
       CASE WHEN n=2 THEN 'горизонтальный' WHEN i%4=0 THEN 'вертикальный' ELSE 'наклонный' END,
       CASE WHEN n=1 THEN start_on-12 ELSE start_on+400 END,
       latitude+CASE WHEN n=2 THEN 0.008 WHEN i%4<>0 THEN 0.003 ELSE 0 END,
       longitude+CASE WHEN n=2 THEN 0.012 WHEN i%4<>0 THEN 0.004 ELSE 0 END,
       1800+i%600+CASE WHEN n=2 THEN 1200 WHEN i%4<>0 THEN 240 ELSE 0 END,1800+i%600
FROM demo JOIN src.well ON well_id=i CROSS JOIN generate_series(1,2) n WHERE n=1 OR i%5=0;
INSERT INTO src.service_change
SELECT i,start_on,CASE WHEN i%7=0 THEN 'inj' ELSE 'prod' END FROM demo UNION ALL
SELECT i,start_on+600,'inj' FROM demo WHERE converts AND i%7<>0;
INSERT INTO src.status_change
SELECT i,start_on,'active' FROM demo UNION ALL
SELECT i,start_on+220,'idle' FROM demo WHERE i%3=0 UNION ALL
SELECT i,start_on+250+i%60,'active' FROM demo WHERE i%3=0 UNION ALL
SELECT i,start_on+960,'closed' FROM demo WHERE closes;
