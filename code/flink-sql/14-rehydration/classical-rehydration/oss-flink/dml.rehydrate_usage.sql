-- Classical rehydration: rebuild keyed usage totals from the append event log.
-- The COALESCE sits before the GROUP BY (unlike cc-flink) so the grouping keys are the sink
-- primary key: the Flink 2.3 planner rejects an upsert sink whose key is hidden by an expression.
INSERT INTO user_usage_summary
WITH deduped_events AS (
    SELECT
        coalesce(key, 'UNKNOWN') AS user_id,
        coalesce(product_id, 'UNKNOWN') AS product_id,
        coalesce(feature_id, 'UNKNOWN') AS feature_id,
        usage_count,
        event_ts
    FROM (
        SELECT
            *,
            ROW_NUMBER() OVER (
                PARTITION BY event_id
                -- DESC keeps the latest copy per event_id: updating result, retracted by the SUM below
                ORDER BY event_ts DESC
            ) AS row_num
        FROM default_catalog.default_database.usage_events
        -- drops the CSV header row, which fails to parse
        WHERE usage_count IS NOT NULL AND event_ts IS NOT NULL
    )
    WHERE row_num = 1
)
SELECT
    user_id,
    product_id,
    feature_id,
    SUM(usage_count) AS total_usage,
    MAX(event_ts) AS last_event_time
FROM deduped_events
GROUP BY user_id, product_id, feature_id;
