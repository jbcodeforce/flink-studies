-- Job 2: resume after job 1 was stopped. The state is rebuilt from a pinned Iceberg snapshot of the
-- aggregate (bounded batch scan, 'streaming'='false'), and Kafka is read from the offsets stored in
-- that same snapshot. SUM over the union is order independent: it does not matter whether a live
-- event or a history row reaches the aggregation first, only the intermediate upserts differ.
-- ${SNAPSHOT_ID} and ${KAFKA_STARTUP} (specific-offsets) are rendered by `make job2`.
INSERT INTO user_usage_summary
SELECT
    user_id,
    product_id,
    feature_id,
    SUM(total_usage) AS total_usage,
    MAX(last_event_time) AS last_event_time,
    MAX(kafka_partition) AS kafka_partition,
    MAX(kafka_offset) AS kafka_offset
FROM (
    SELECT user_id, product_id, feature_id, total_usage, last_event_time, kafka_partition, kafka_offset
    FROM user_usage_summary /*+ OPTIONS('snapshot-id' = '${SNAPSHOT_ID}', 'streaming' = 'false') */
    UNION ALL
    SELECT key, product_id, feature_id, usage_count, event_ts, kafka_partition, kafka_offset
    FROM default_catalog.default_database.usage_events
)
GROUP BY user_id, product_id, feature_id;
