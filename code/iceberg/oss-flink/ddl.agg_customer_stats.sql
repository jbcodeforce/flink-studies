CREATE TABLE IF NOT EXISTS agg_customer_stats (
    customer_id BIGINT,
    customer_name STRING,
    rides BIGINT,
    total_spent DECIMAL(38, 2),
    avg_fare DECIMAL(38, 6),
    favourite_pickup_zone STRING,
    PRIMARY KEY (customer_id) NOT ENFORCED
) WITH ('format-version' = '2', 'write.upsert.enabled' = 'true');
