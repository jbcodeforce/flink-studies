CREATE TABLE IF NOT EXISTS fact_rides (
    ride_id BIGINT,
    customer_id BIGINT,
    driver_id BIGINT,
    pickup_zone STRING,
    dropoff_zone STRING,
    distance_km DECIMAL(6, 1),
    duration_min INT,
    fare DECIMAL(10, 2),
    status STRING,
    driver_rating INT,
    event_time TIMESTAMP(6)
) WITH ('format-version' = '2');
