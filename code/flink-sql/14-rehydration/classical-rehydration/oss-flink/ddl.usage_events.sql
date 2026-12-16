-- Append-only usage event log, read from a CSV file (bounded source).
-- No WATERMARK: nothing here is event-time based, and the header row has a NULL event_ts.
-- Lives in the in-memory default_catalog (lost when the session ends), not in the Iceberg catalog,
-- which cannot hold a filesystem table. Fully qualified because init_session.sql already switched
-- the current catalog to local_iceberg.
-- ${EVENTS_CSV} is rendered by `make render`.
CREATE TABLE IF NOT EXISTS default_catalog.default_database.usage_events (
    key STRING,
    product_id STRING,
    feature_id STRING,
    event_id STRING,
    usage_count BIGINT,
    event_time STRING,
    event_ts AS TRY_CAST(event_time AS TIMESTAMP_LTZ(3))
) WITH (
    'connector' = 'filesystem',
    'path' = 'file://${EVENTS_CSV}',
    'format' = 'csv',
    'csv.ignore-parse-errors' = 'true'
);
