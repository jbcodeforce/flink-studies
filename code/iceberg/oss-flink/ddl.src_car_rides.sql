-- Bounded: ride_id 1..ROWS at RATE rows per second. Every other column is a pure function of ride_id (pseudo-random but
-- reproducible), so fact_rides and dim_enriched_rides, read by two jobs, hold identical rides and validation has exact expectations.
CREATE TABLE IF NOT EXISTS default_catalog.default_database.src_car_rides (
    ride_id BIGINT,
    customer_id AS MOD(ride_id * 7919 + 13, ${N_CUSTOMERS}) + 1,
    driver_id AS MOD(ride_id * 104729 + 7, ${N_DRIVERS}) + 1,
    pickup_zone AS ARRAY['airport', 'downtown', 'station', 'harbor', 'campus', 'old-town'][CAST(MOD(ride_id * 31, 6) AS INT) + 1],
    dropoff_zone AS ARRAY['airport', 'downtown', 'station', 'harbor', 'campus', 'old-town'][CAST(MOD(ride_id * 17 + 3, 6) AS INT) + 1],
    distance_km AS CAST(1 + MOD(ride_id * 29, 300) / 10.0 AS DECIMAL(6, 1)),
    duration_min AS CAST(5 + MOD(ride_id * 13, 55) AS INT),
    fare_cents AS CAST(500 + MOD(ride_id * 9973, 7500) AS INT),
    fare AS CAST(CAST(500 + MOD(ride_id * 9973, 7500) AS DECIMAL(10, 2)) / 100 AS DECIMAL(10, 2)),
    status AS CASE WHEN MOD(ride_id, 10) = 0 THEN 'cancelled' ELSE 'completed' END,
    driver_rating AS CAST(MOD(ride_id * 11, 5) + 1 AS INT),
    event_time AS TIMESTAMPADD(SECOND, CAST(ride_id AS INT), TIMESTAMP '2026-01-01 00:00:00')
) WITH (
    'connector' = 'datagen',
    'rows-per-second' = '${RATE}',
    'number-of-rows' = '${ROWS}',
    'fields.ride_id.kind' = 'sequence',
    'fields.ride_id.start' = '1',
    'fields.ride_id.end' = '${ROWS}'
);
