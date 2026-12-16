-- Job 1: aggregate the whole topic from the earliest offset, upsert into Iceberg.
-- Kafka keys events by user, so one user (hence one aggregate row) maps to one partition.
INSERT INTO user_usage_summary
SELECT
    key AS user_id,
    product_id,
    feature_id,
    SUM(usage_count) AS total_usage,
    MAX(event_ts) AS last_event_time,
    MAX(kafka_partition) AS kafka_partition,
    MAX(kafka_offset) AS kafka_offset
FROM default_catalog.default_database.usage_events
GROUP BY key, product_id, feature_id;
