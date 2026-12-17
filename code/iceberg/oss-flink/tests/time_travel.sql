-- The first snapshot of fact_rides holds some rides, but not all of them.
SET 'execution.runtime-mode' = 'batch';
SET 'sql-client.execution.result-mode' = 'tableau';
SELECT 'time_travel_first_snapshot' AS chk, CAST(${ROWS} AS BIGINT) AS expected, COUNT(*) AS actual,
       CASE WHEN COUNT(*) > 0 AND COUNT(*) < ${ROWS} THEN 'PASS' ELSE 'FAIL' END AS status
FROM fact_rides /*+ OPTIONS('snapshot-id'='${SNAPSHOT_ID}') */;
