BEGIN;
SET LOCAL lock_timeout = '1s';
SET LOCAL statement_timeout = '5s';
CREATE SCHEMA IF NOT EXISTS collatz;
COMMIT;
