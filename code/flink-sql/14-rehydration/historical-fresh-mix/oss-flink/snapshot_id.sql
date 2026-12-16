SET 'execution.runtime-mode' = 'batch';
SET 'sql-client.execution.result-mode' = 'tableau';
SELECT snapshot_id FROM `user_usage_summary$snapshots` ORDER BY committed_at DESC LIMIT 1;
