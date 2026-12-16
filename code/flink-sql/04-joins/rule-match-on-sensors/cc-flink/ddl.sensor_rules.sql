-- Versioned table: the temporal join must match the full primary key.
CREATE TABLE sensor_rules (
  tenant_id       STRING NOT NULL,
  parameter_id    BIGINT NOT NULL,   -- acts as device type
  rule_id         BIGINT NOT NULL,
  low_threshold   BIGINT,
  high_threshold  BIGINT,
  creation_date   TIMESTAMP(3),
  PRIMARY KEY(tenant_id, parameter_id) NOT ENFORCED,
  WATERMARK FOR creation_date AS creation_date - INTERVAL '5' SECOND
) DISTRIBUTED BY HASH(tenant_id, parameter_id) INTO 1 BUCKETS WITH (
  'changelog.mode' = 'upsert',
  'key.format' = 'avro-registry',
  'value.format' = 'avro-registry',
  'value.fields-include' = 'all'
);
