-- ${WAREHOUSE} is rendered by `make render` into output/.
SET 'execution.runtime-mode' = 'streaming';
SET 'execution.checkpointing.interval' = '5s';
-- Needed for the /*+ OPTIONS(...) */ table hints used to pin an Iceberg snapshot.
SET 'table.dynamic-table-options.enabled' = 'true';
-- The Iceberg source infers its parallelism from the number of file splits. Frequent upsert commits
-- leave many small files (57 after a short run, so parallelism 7), more than the local TaskManager's
-- slots: the job then fails with NoResourceAvailableException. Use the default parallelism instead.
SET 'table.exec.iceberg.infer-source-parallelism' = 'false';

CREATE CATALOG local_iceberg WITH (
    'type' = 'iceberg',
    'catalog-type' = 'hadoop',
    'warehouse' = 'file://${WAREHOUSE}'
);

USE CATALOG local_iceberg;
CREATE DATABASE IF NOT EXISTS usage;
USE usage;
