SET 'execution.runtime-mode' = 'streaming';
-- Iceberg commits on a checkpoint.
SET 'execution.checkpointing.interval' = '10s';
-- Needed for the /*+ OPTIONS(...) */ hints used to stream-read an Iceberg table.
SET 'table.dynamic-table-options.enabled' = 'true';
-- The Iceberg source infers its parallelism from the file splits: with many small files it asks for more slots than the TaskManager has.
SET 'table.exec.iceberg.infer-source-parallelism' = 'false';
-- Bounded run: the regular join state can be dropped one hour after its last access.
SET 'table.exec.state.ttl' = '1 h';

CREATE CATALOG polaris WITH (
    'type' = 'iceberg',
    'catalog-type' = 'rest',
    'uri' = '${POLARIS_URI}/api/catalog',
    'warehouse' = '${POLARIS_CATALOG}',
    'credential' = '${FLINK_CLIENT_ID}:${FLINK_CLIENT_SECRET}',
    'scope' = 'PRINCIPAL_ROLE:ALL',
    'io-impl' = 'org.apache.iceberg.aws.s3.S3FileIO',
    's3.endpoint' = '${S3_ENDPOINT}',
    's3.path-style-access' = 'true',
    's3.access-key-id' = '${S3_ACCESS_KEY}',
    's3.secret-access-key' = '${S3_SECRET_KEY}',
    'client.region' = '${S3_REGION}'
);

USE CATALOG polaris;
CREATE DATABASE IF NOT EXISTS ${POLARIS_NAMESPACE};
USE ${POLARIS_NAMESPACE};
