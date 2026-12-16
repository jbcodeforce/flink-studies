-- Placeholders ${WAREHOUSE} are rendered by `make render` into output/.
-- Bounded source: the final checkpoint at end of input commits the Iceberg snapshot.
SET 'execution.runtime-mode' = 'streaming';
SET 'execution.checkpointing.interval' = '10s';
-- Make INSERT block until the job finishes, so a script can run INSERT then SELECT.
SET 'table.dml-sync' = 'true';

CREATE CATALOG local_iceberg WITH (
    'type' = 'iceberg',
    'catalog-type' = 'hadoop',
    'warehouse' = 'file://${WAREHOUSE}'
);

USE CATALOG local_iceberg;
CREATE DATABASE IF NOT EXISTS usage;
USE usage;
