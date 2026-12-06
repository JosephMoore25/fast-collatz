-- +goose Up
SET LOCAL lock_timeout = '1s';
SET LOCAL statement_timeout = '5s';

CREATE TABLE collatz.runs (
    id TEXT PRIMARY KEY,
    -- Decimal strings preserve range endpoints beyond 64 bits.
    start_value TEXT NOT NULL,
    end_value TEXT NOT NULL,
    bits BIGINT NOT NULL CHECK (bits BETWEEN 12 AND 72),
    rules TEXT NOT NULL,
    next_range BIGINT NOT NULL DEFAULT 0 CHECK (next_range >= 0)
);

CREATE TABLE collatz.ranges (
    run_id TEXT NOT NULL REFERENCES collatz.runs (id),
    ordinal BIGINT NOT NULL CHECK (ordinal >= 0),
    token TEXT NOT NULL UNIQUE,
    worker TEXT NOT NULL,
    expires_ms BIGINT NOT NULL,
    -- NULL marks unfinished work. Completed rows retain the canonical result JSON.
    result TEXT,
    PRIMARY KEY (run_id, ordinal)
);

CREATE INDEX ranges_unfinished
    ON collatz.ranges (run_id, ordinal)
    WHERE result IS NULL;
