-- Append-only usage event log, read from a CSV file (bounded source).
-- No WATERMARK: nothing here is event-time based, and the header row has a NULL event_ts.
-- TEMPORARY: the Iceberg catalog cannot hold a filesystem table.
-- ${EVENTS_CSV} is rendered by `make render`.
CREATE TEMPORARY TABLE IF NOT EXISTS usage_events (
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
