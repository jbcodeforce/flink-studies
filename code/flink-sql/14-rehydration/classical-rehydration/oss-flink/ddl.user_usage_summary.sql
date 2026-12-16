-- Rehydrated current-state sink: one row per user + product + feature, Iceberg v2 with upsert.
-- The PRIMARY KEY becomes the equality-delete key.
CREATE TABLE IF NOT EXISTS user_usage_summary (
    user_id STRING NOT NULL,
    product_id STRING NOT NULL,
    feature_id STRING NOT NULL,
    total_usage BIGINT,
    last_event_time TIMESTAMP_LTZ(3),
    PRIMARY KEY (user_id, product_id, feature_id) NOT ENFORCED
) WITH (
    'format-version' = '2',
    'write.upsert.enabled' = 'true'
);
