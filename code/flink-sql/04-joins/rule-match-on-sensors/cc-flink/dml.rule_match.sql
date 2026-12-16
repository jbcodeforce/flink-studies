CREATE TABLE sensor_rule_matches AS
SELECT
  s.tenant_id,
  s.sensor_id,
  s.measured_value,
  r.low_threshold,
  r.high_threshold,
  CASE
    WHEN s.measured_value < r.low_threshold  THEN 'BELOW'
    WHEN s.measured_value > r.high_threshold THEN 'ABOVE'
    ELSE 'OK'
  END AS status
FROM sensors s
LEFT JOIN sensor_rules FOR SYSTEM TIME AS OF s.created_at AS r
  ON  s.tenant_id    = r.tenant_id
  AND s.parameter_id = r.parameter_id;
