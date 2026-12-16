SET 'execution.runtime-mode' = 'batch';
SET 'sql-client.execution.result-mode' = 'tableau';
SELECT 'TOTAL' AS k, SUM(total_usage) AS a, COUNT(*) AS b FROM user_usage_summary;
SELECT 'OFFSET' AS k, kafka_partition AS a, MAX(kafka_offset) AS b FROM user_usage_summary GROUP BY kafka_partition;
