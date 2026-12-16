# Classical Rehydration on Apache Flink OSS

## Goal

Build per-user usage totals from the append-only `usage_events` log and upsert them into `user_usage_summary`, an Apache Iceberg **Sink table** in a local Hadoop **Catalog**. Re-running the job updates rows in place instead of duplicating them.

Flink is also used to query Iceberg table directly via batch.

```sql
SET 'execution.runtime-mode' = 'batch';
SET 'sql-client.execution.result-mode' = 'tableau';
SELECT COUNT(*) AS row_count FROM user_usage_summary;
SELECT * FROM user_usage_summary ORDER BY user_id, product_id, feature_id;
```

## Status

12/15/2026: validated

Needs the Flink distribution and local Hadoop described in [deployment/product-tar](../../../../../deployment/product-tar/README.md) (`install-flink-local.sh`, `install-hadoop-local.sh`, `install-iceberg-hive-lib.sh`).

## Implementation approach

- Filesystem source: the CSV log [`../../data/usage_events.csv`](../../data/usage_events.csv), a bounded source table created in the in-memory `default_catalog` (session only), because the Iceberg catalog cannot hold a filesystem table. The job reads `default_catalog.default_database.usage_events` and writes `local_iceberg.usage.user_usage_summary`: two catalogs in one statement. The source table could have been a Kafka topic. It is a csv tables to make the demonstration simpler.
- Iceberg sink: format version 2 with `write.upsert.enabled`. The table `PRIMARY KEY (user_id, product_id, feature_id)` is the equality-delete key.
- Catalog: Iceberg Hadoop catalog on local files, warehouse in `output/warehouse/` (gitignored). 
- Files: `init_session.sql` (catalog, checkpointing), `ddl.usage_events.sql`, `ddl.user_usage_summary.sql`, `dml.rehydrate_usage.sql`, `validate.sql`. `make render` fills the `${WAREHOUSE}` and `${EVENTS_CSV}` placeholders with absolute paths in `output/`, because a relative path in a job resolves against the TaskManager's working directory.
- Differences from `cc-flink`: no watermark (the CSV header row has a NULL `event_ts`), and `COALESCE` runs before the `GROUP BY` because the Flink 2.3 planner rejects an upsert sink whose primary key is hidden behind an expression.

## How to run

Prerequisites: Flink 2.3.x and Hadoop installed under `deployment/product-tar`, and `make` on the path.

```sh
cd code/flink-sql/14-rehydration/classical-rehydration/oss-flink
make start      # JobManager, TaskManager, SQL Gateway (also sets HADOOP_CLASSPATH)
make run        # dedup + aggregate the CSV, upsert into Iceberg (waits for the job to finish)
make validate   # row count and rows, read in batch mode
make replay     # same job over usage_events_replay.csv: the original log plus 3 rows
make validate
make stop
make clean      # delete output/ (the warehouse)
```

The job is bounded: when the CSV is fully read, Flink takes a final checkpoint and the Iceberg commit happens. With an unbounded source the commit happens at each checkpoint (10 s in `init_session.sql`).

## How to validate

After `make run`, `validate` returns 7 rows. `evt-0005` appears twice in the log and counts once (event for `user-003`).

| user_id | product_id | feature_id | total_usage |
| --- | --- | --- | --- |
| user-001 | prod-analytics | feat-dashboard | 9 |
| user-001 | prod-analytics | feat-export | 2 |
| user-002 | prod-analytics | feat-dashboard | 14 |
| user-002 | prod-streaming | feat-connector | 3 |
| user-003 | prod-streaming | feat-connector | 12 |
| user-004 | prod-ml | feat-inference | 20 |
| user-004 | prod-ml | feat-training | 1 |

After `make replay` on top, `validate` returns 8 rows: still one per key, `user-001 / feat-dashboard` is updated to 19 (new `evt-0010`), and `user-005 / prod-ml / feat-training` is added with 7 (`evt-0011` is duplicated in the file and counts once). Running `make run` again returns to the 7-row state, so repeated runs never add duplicate keys.

## Small files

Each commit writes new data files and equality-delete files, so frequent checkpoints create many small files (`ls output/warehouse/usage/user_usage_summary/data`). Production tables need compaction (the Iceberg `rewrite_data_files` action). It is out of scope here.
