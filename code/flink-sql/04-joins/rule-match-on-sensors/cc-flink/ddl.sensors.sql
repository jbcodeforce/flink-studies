CREATE TABLE sensors (
  tenant_id      STRING NOT NULL,
  sensor_id      BIGINT NOT NULL,
  parameter_id   BIGINT NOT NULL,
  measured_value BIGINT,
  created_at     TIMESTAMP(3),
  WATERMARK FOR created_at AS created_at - INTERVAL '5' SECOND
) WITH (
  'changelog.mode' = 'append',
  'value.format' = 'avro-registry'
);
