-- Bounded: driver_id 1..N_DRIVERS.
CREATE TABLE IF NOT EXISTS default_catalog.default_database.src_drivers (
    driver_id BIGINT,
    name AS CONCAT('driver-', CAST(driver_id AS STRING)),
    city AS ARRAY['Paris', 'Lyon', 'Nice', 'Lille', 'Nantes'][CAST(MOD(driver_id, 5) AS INT) + 1],
    vehicle_type AS ARRAY['sedan', 'suv', 'van', 'electric'][CAST(MOD(driver_id, 4) AS INT) + 1],
    joined_date AS CAST(TIMESTAMPADD(DAY, CAST(MOD(driver_id * 53, 900) AS INT), TIMESTAMP '2023-01-01 00:00:00') AS DATE)
) WITH (
    'connector' = 'datagen',
    'number-of-rows' = '${N_DRIVERS}',
    'fields.driver_id.kind' = 'sequence',
    'fields.driver_id.start' = '1',
    'fields.driver_id.end' = '${N_DRIVERS}'
);
