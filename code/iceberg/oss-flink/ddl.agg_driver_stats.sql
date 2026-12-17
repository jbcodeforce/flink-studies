CREATE TABLE IF NOT EXISTS agg_driver_stats (
    driver_id BIGINT,
    driver_name STRING,
    rides BIGINT,
    total_fare DECIMAL(38, 2),
    avg_rating DOUBLE,
    total_distance_km DECIMAL(38, 1),
    PRIMARY KEY (driver_id) NOT ENFORCED
) WITH ('format-version' = '2', 'write.upsert.enabled' = 'true');
