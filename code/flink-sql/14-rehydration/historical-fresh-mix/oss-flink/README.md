# Historical + Fresh Mix on Apache Flink OSS

## Goal

Show a stateful aggregation that is stopped and resumed without losing or double counting an event. Job 1 aggregates the Kafka topic `usage_events` into an Apache Iceberg **Sink table**. 

![](../docs/oss-rehydration.drawio.png)

After it is stopped, job 2 rebuilds its state from a snapshot of that same table (the history) and continues from the Kafka offsets stored in the snapshot (the fresh events).

The statement does not restart from a savepoint.

### How the flow works
1. The producer sends JSON to local Kafka (topic usage_events, 3 partitions) and keeps running throughout. Producer also write some ledger.json so we can do some comparison.
2. Job 1 aggregates the topic into the Iceberg upsert table `user_usage_summary`. The table has two extra columns, `kafka_partition` and `kafka_offset`, so offsets commit in the same snapshot as the totals.
3. Cancel job 1 mid-stream, while the producer kept sending. Its last committed offsets are saved.
4. make snapshot reads the latest snapshot id and the next offset per partition.
5. Job 2 reads the table pinned at that snapshot, unions it with Kafka from those offsets, and upserts the sums back. Flink accepted reading and writing the same table in one job, so no need a fallback copy.
6. Stop the producer, and make validate compared the table against the ledger.

## Status

Ready. Validated 12/15/2026

Needs Flink 2.3.x, Hadoop and Kafka from [deployment/product-tar](../../../../deployment/product-tar/README.md). 

This Flavor does not follow the `cc-flink` design: there is no separate `usage_snapshots` topic, and the history is the aggregate's own earlier state.

### Some tricks

* The Flink Iceberg source connector infers its parallelism from the number of file splits. The table had 57 small data files from the frequent upsert commits, so the source vertex asked for 7 slots. The local cluster has 1 TaskManager with 1 slot, so the job restarted forever. `init_session.sql` needs to set `table.exec.iceberg.infer-source-parallelism = false`, so the source runs at parallelism 1.

## Implementation approach

- Source: local Kafka topic `usage_events` (3 partitions), plain JSON values, no Schema Registry. `kafka_partition` and `kafka_offset` are read as metadata columns. The table lives in the Flink in-memory `default_catalog`.
- Producer code, produces records to this topic, and persist ledger data for test validation
- Sink: Iceberg v2 table `user_usage_summary` with upsert (`PRIMARY KEY (user_id, product_id, feature_id)`), in a Hadoop **Catalog** under `output/warehouse/` (gitignored). It has two extra columns, `kafka_partition` and `kafka_offset`: the position of the last event folded into the row. They commit in the same Iceberg snapshot as `total_usage`, so data and offsets cannot diverge. The producer keys by user_id, so one aggregate row always comes from one partition.
- Job 1, `dml.build_usage.sql`: `SUM(usage_count)` grouped by key, from the earliest offset.
- Job 2, `dml.resume_usage.sql`: `SUM` over `UNION ALL` of the table pinned at a snapshot (`'snapshot-id'`, `'streaming'='false'`, a bounded scan) and the Kafka stream from `scan.startup.specific-offsets`. The sum is order independent, so no watermark is needed: it does not matter whether a history row or a live event reaches the aggregation first. Only the intermediate upserts differ, and the final totals do not.
- Offsets come from the table, not from Kafka consumer-group commits, which are committed separately from Iceberg and would allow a double count. For the same reason any cancel of job 1 is safe: only committed snapshots count.
- `render.py` fills `${...}` placeholders of the Flink SQL files into `output/` and merge into a unique SQL `run1.sql or run2.sql`.
- `check_ledger.py` compares the table with the producer ledger.

## How to run

* Execute the first job
```sh
cd code/flink-sql/14-rehydration/historical-fresh-mix/oss-flink
make jars        # one time: Kafka connector into the shared Flink lib/
make start       # Flink cluster (restart it if it was running before make jars)
make kafka-up    # local Kafka (KRaft) on localhost:9092
make produce     # continuous producer in the background, keeps a ledger of acknowledged events
make consume     # print topic messages with key, partition, offset (MAX=20 FROM=earliest|latest PARTITION=n)
make job1        # Kafka -> Iceberg aggregate, runs until cancelled
```

* Verify in Flink console

![](../docs/job1-running.png)

* Cancel the job 1
```sh
make wait-commit # first Iceberg commit
make cancel      # stop job 1 (producer keeps producing); waits until the job is terminal and all slots are free
make snapshot    # latest snapshot id and the next offset per partition -> output/resume.env
```

* Restart the new job 2, wait a moment and stop producer.
```sh
make job2        # pinned snapshot + Kafka from those offsets
make stop-producer
make validate    # wait for lag 0, cancel job 2, compare table and ledger
make stop        # stop Flink and verify no JobManager, TaskManager or SQL Gateway process is left
make kafka-down
make clean       # delete output/ (warehouse, ledger) only
make reset       # start over: stop producer and Flink, delete the topic and consumer group, remove output/, then check
```

* The producer reads its broker and credentials from environment variables (`KAFKA_BOOTSTRAP_SERVERS`, `KAFKA_API_KEY`, ... see `cm_py_lib/config.py`). The Makefile points it at the local PLAINTEXT broker and blanks any inherited Confluent Cloud credentials. 
* When the producer stop is trace the ledger metrics so we can validate results:
```sh
{
  "events": 4921,
  "total_usage": 14819,
  "last_offsets": {
    "0": 561,
    "1": 2192,
    "2": 2764
  }
}
```


## How to validate

`make validate` ends with `MATCH` when, between the producer ledger and the table:

- `total_usage` is the same (sum of `usage_count` of every acknowledged event), and
- the highest `kafka_offset` per partition is the same.

The run records `events=599 total_usage=1880`, with 60 aggregate rows (10 users x 2 products x 3 features). A lost event lowers the total, and a double counted one raises it. The producer runs through the stop and restart, so events arrive while no job is running. After `make snapshot`, `output/resume.env` shows the offsets job 1 had reached, and the final offsets are higher: the difference came through job 2.

## Small files

Each checkpoint commit adds data and equality-delete files. Production tables need compaction (Iceberg `rewrite_data_files`). It is out of scope here.
