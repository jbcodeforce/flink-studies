-- Batch reads of the Iceberg tables compared with ground truth computed from the bounded sources (rendered with a high RATE).
-- Each query prints `chk | expected | actual | status`; the Makefile fails on any FAIL or a missing PASS.
SET 'execution.runtime-mode' = 'batch';
SET 'sql-client.execution.result-mode' = 'tableau';

SELECT 'fact_rides_rows' AS chk, CAST(${ROWS} AS BIGINT) AS expected, COUNT(*) AS actual,
       CASE WHEN COUNT(*) = ${ROWS} THEN 'PASS' ELSE 'FAIL' END AS status FROM fact_rides;

SELECT 'enriched_rides_rows' AS chk, CAST(${ROWS} AS BIGINT) AS expected, COUNT(*) AS actual,
       CASE WHEN COUNT(*) = ${ROWS} THEN 'PASS' ELSE 'FAIL' END AS status FROM dim_enriched_rides;

SELECT 'dim_customers_rows' AS chk, CAST(${N_CUSTOMERS} AS BIGINT) AS expected, COUNT(*) AS actual,
       CASE WHEN COUNT(*) = ${N_CUSTOMERS} AND COUNT(DISTINCT customer_id) = ${N_CUSTOMERS} THEN 'PASS' ELSE 'FAIL' END AS status FROM dim_customers;

SELECT 'dim_drivers_rows' AS chk, CAST(${N_DRIVERS} AS BIGINT) AS expected, COUNT(*) AS actual,
       CASE WHEN COUNT(*) = ${N_DRIVERS} AND COUNT(DISTINCT driver_id) = ${N_DRIVERS} THEN 'PASS' ELSE 'FAIL' END AS status FROM dim_drivers;

-- Fares in cents: exact, whatever the summation order.
SELECT 'fare_cents_fact_vs_source' AS chk, t.v AS expected, f.v AS actual,
       CASE WHEN t.v = f.v THEN 'PASS' ELSE 'FAIL' END AS status
FROM (SELECT SUM(CAST(fare_cents AS BIGINT)) AS v FROM default_catalog.default_database.src_car_rides) AS t,
     (SELECT SUM(CAST(fare * 100 AS BIGINT)) AS v FROM fact_rides) AS f;

SELECT 'fare_cents_enriched_vs_source' AS chk, t.v AS expected, f.v AS actual,
       CASE WHEN t.v = f.v THEN 'PASS' ELSE 'FAIL' END AS status
FROM (SELECT SUM(CAST(fare_cents AS BIGINT)) AS v FROM default_catalog.default_database.src_car_rides) AS t,
     (SELECT SUM(CAST(fare * 100 AS BIGINT)) AS v FROM dim_enriched_rides) AS f;

SELECT 'fare_cents_agg_driver_vs_source' AS chk, t.v AS expected, f.v AS actual,
       CASE WHEN t.v = f.v THEN 'PASS' ELSE 'FAIL' END AS status
FROM (SELECT SUM(CAST(fare_cents AS BIGINT)) AS v FROM default_catalog.default_database.src_car_rides) AS t,
     (SELECT SUM(CAST(total_fare * 100 AS BIGINT)) AS v FROM agg_driver_stats) AS f;

SELECT 'fare_cents_agg_customer_vs_source' AS chk, t.v AS expected, f.v AS actual,
       CASE WHEN t.v = f.v THEN 'PASS' ELSE 'FAIL' END AS status
FROM (SELECT SUM(CAST(fare_cents AS BIGINT)) AS v FROM default_catalog.default_database.src_car_rides) AS t,
     (SELECT SUM(CAST(total_spent * 100 AS BIGINT)) AS v FROM agg_customer_stats) AS f;

-- Upsert tables: one row per key, and the per-key ride counts add up to the number of rides.
SELECT 'agg_driver_rows_unique_rides' AS chk, CAST(${ROWS} AS BIGINT) AS expected, SUM(rides) AS actual,
       CASE WHEN SUM(rides) = ${ROWS} AND COUNT(*) = ${N_DRIVERS} AND COUNT(DISTINCT driver_id) = COUNT(*) THEN 'PASS' ELSE 'FAIL' END AS status
FROM agg_driver_stats;

SELECT 'agg_customer_rows_unique_rides' AS chk, CAST(${ROWS} AS BIGINT) AS expected, SUM(rides) AS actual,
       CASE WHEN SUM(rides) = ${ROWS} AND COUNT(*) = ${N_CUSTOMERS} AND COUNT(DISTINCT customer_id) = COUNT(*) THEN 'PASS' ELSE 'FAIL' END AS status
FROM agg_customer_stats;

-- Iceberg metadata table: several checkpoints committed several snapshots.
SELECT 'fact_rides_snapshots_gt_1' AS chk, CAST(2 AS BIGINT) AS expected, COUNT(*) AS actual,
       CASE WHEN COUNT(*) > 1 THEN 'PASS' ELSE 'FAIL' END AS status FROM `fact_rides$snapshots`;
