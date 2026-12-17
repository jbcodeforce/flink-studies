SET 'execution.runtime-mode' = 'batch';
SET 'sql-client.execution.result-mode' = 'tableau';
SELECT 'SNAPSHOT' AS k, snapshot_id FROM `fact_rides$snapshots` ORDER BY committed_at ASC LIMIT 1;
