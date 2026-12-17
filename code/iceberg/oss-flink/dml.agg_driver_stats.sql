-- Reads the append-only dim_enriched_rides from Iceberg: the whole table first, then each new snapshot (the default strategy starts at the latest snapshot) and upserts one row per driver.
INSERT INTO agg_driver_stats
SELECT driver_id, MAX(driver_name), COUNT(*), SUM(fare), AVG(CAST(driver_rating AS DOUBLE)), SUM(distance_km)
FROM dim_enriched_rides /*+ OPTIONS('streaming'='true', 'starting-strategy'='TABLE_SCAN_THEN_INCREMENTAL', 'monitor-interval'='5s') */
GROUP BY driver_id;
