-- Current-state aggregate, Iceberg v2 with upsert. It is both the sink and, for the resumed job,
-- the history. kafka_partition and kafka_offset are the position of the last event folded into the
-- row: they commit in the same Iceberg snapshot as total_usage, so data and offsets cannot diverge.
CREATE TABLE IF NOT EXISTS user_usage_summary (
    user_id STRING NOT NULL,
    product_id STRING NOT NULL,
    feature_id STRING NOT NULL,
    total_usage BIGINT,
    last_event_time TIMESTAMP_LTZ(3),
    kafka_partition INT,
    kafka_offset BIGINT,
    PRIMARY KEY (user_id, product_id, feature_id) NOT ENFORCED
) WITH (
    'format-version' = '2',
    'write.upsert.enabled' = 'true'
);
