\set ON_ERROR_STOP on
BEGIN;
\ir ddl/schema.sql
\ir data/demo.sql
\ir ddl/vault.sql
-- Хабы, линки и сателлиты DV2 заполняются до создания DM.
\ir data/load_vault.sql
\ir mart/schema.sql
\ir queries/verify.sql
COMMIT;
\ir queries/business.sql
