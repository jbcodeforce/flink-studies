SET 'execution.runtime-mode' = 'batch';
SET 'sql-client.execution.result-mode' = 'tableau';
SELECT COUNT(*) AS row_count FROM user_usage_summary;
SELECT * FROM user_usage_summary ORDER BY user_id, product_id, feature_id;
