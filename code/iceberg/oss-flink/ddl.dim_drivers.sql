CREATE TABLE IF NOT EXISTS dim_drivers (
    driver_id BIGINT,
    name STRING,
    city STRING,
    vehicle_type STRING,
    joined_date DATE,
    PRIMARY KEY (driver_id) NOT ENFORCED
) WITH ('format-version' = '2', 'write.upsert.enabled' = 'true');
