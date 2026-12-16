SET 'execution.runtime-mode' = 'batch';
SET 'sql-client.execution.result-mode' = 'tableau';
-- Next offset to read per partition = last offset folded into the snapshot + 1.
SELECT 'OFFSET' AS k, kafka_partition, MAX(kafka_offset) + 1 AS next_offset
FROM user_usage_summary /*+ OPTIONS('snapshot-id' = '${SNAPSHOT_ID}') */
GROUP BY kafka_partition;
