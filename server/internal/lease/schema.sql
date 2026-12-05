CREATE TABLE IF NOT EXISTS runs (
    id TEXT PRIMARY KEY,
    start_value TEXT NOT NULL,
    end_value TEXT NOT NULL,
    bits INTEGER NOT NULL,
    rules TEXT NOT NULL,
    next_range BIGINT NOT NULL DEFAULT 0
);

CREATE TABLE IF NOT EXISTS ranges (
    run_id TEXT NOT NULL REFERENCES runs(id),
    ordinal BIGINT NOT NULL,
    token TEXT NOT NULL UNIQUE,
    worker TEXT NOT NULL,
    expires_ms BIGINT NOT NULL,
    result TEXT,
    PRIMARY KEY (run_id, ordinal)
);

CREATE INDEX IF NOT EXISTS ranges_unfinished ON ranges (run_id, ordinal) WHERE result IS NULL;
