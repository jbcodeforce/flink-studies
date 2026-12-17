CREATE TABLE IF NOT EXISTS dim_enriched_rides (
    ride_id BIGINT,
    customer_id BIGINT,
    customer_name STRING,
    customer_city STRING,
    customer_segment STRING,
    driver_id BIGINT,
    driver_name STRING,
    driver_city STRING,
    vehicle_type STRING,
    pickup_zone STRING,
    dropoff_zone STRING,
    distance_km DECIMAL(6, 1),
    duration_min INT,
    fare DECIMAL(10, 2),
    status STRING,
    driver_rating INT,
    event_time TIMESTAMP(6)
) WITH ('format-version' = '2');
