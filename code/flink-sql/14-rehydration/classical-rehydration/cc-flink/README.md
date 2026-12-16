# Classical Rehydration on Confluent Cloud

## Goal

Stream append usage events into a compact upsert summary table. Replay from the earliest offset to rehydrate state after a deploy or restart.

## Status

Ready (12/14/2026). Requires a Confluent Cloud environment with a Flink compute pool. Not yet run end to end after the `cc-flink` rename.

### Files

| File | Purpose |
|------|---------|
| `cc-flink/ddl.usage_events.sql` | Append source table (`key`, raw Kafka key, json-registry value) |
| `cc-flink/ddl.user_usage_summary.sql` | Upsert sink with compact policy |
| `cc-flink/dml.rehydrate_usage.sql` | Continuous rehydration pipeline |
| `producers/produce_usage_events.py` | Test event producer |


## Prerequisites

* For Confluent Cloud set the credentials (see [code/flink-sql/tools/README.md](../../../tools/README.md)):
```sh
source ../../../../set_env.sh      # Confluent Cloud credentials
```

## Implementation approach

- Flink SQL in this folder: `ddl.usage_events.sql` (append source, `earliest-offset`), `ddl.user_usage_summary.sql` (upsert sink, compact), `dml.rehydrate_usage.sql` (dedup by `event_id`, then `SUM`).
- Deployed with `deploy_manifest.json` through `tools.mk`. Statement names start with `cc-flink-classical-`.
- Test events come from [`./producers`](./producers/).


### json-registry timestamps

With `value.format = 'json-registry'`, JSON Schema `format: date-time` fields materialize as **STRING** in Flink, not `TIMESTAMP_LTZ`. A STRING column cannot carry a `WATERMARK`.

Source DDL therefore declares:

- `event_time STRING` — matches the JSON payload / Schema Registry type
- `event_ts AS CAST(event_time AS TIMESTAMP_LTZ(3))` — computed column for ordering and watermarks
- `WATERMARK FOR event_ts AS event_ts - INTERVAL '5' SECOND`
- `'key.format' = 'raw'` on source tables — producers send plain UTF-8 keys (`user_id`), not Schema Registry wire format

Producers emit UTC strings as `yyyy-MM-dd HH:mm:ss.SSS` (e.g. `2026-06-29 23:51:37.231`). Flink `CAST(... AS TIMESTAMP_LTZ(3))` does not parse ISO-8601 `T`/`Z` forms. Pipelines use the computed `event_ts` column.


## How to run

```sh
make sync
make deploy-ddl                     # usage_events + user_usage_summary
make deploy-pipeline                # dml.rehydrate_usage.sql

cd ./producers && uv sync
uv run produce_usage_events.py --count 30
uv run produce_usage_events.py --count 10 --with-duplicates
```

Teardown: `make undeploy-pipeline && make drop-tables`. Both demos in this folder define `usage_events`, so drop tables before deploying the other one.

## How to validate

```sql
SELECT * FROM usage_events LIMIT 20;

SELECT * FROM user_usage_summary ORDER BY total_usage DESC LIMIT 20;

SELECT user_id, COUNT(*) AS feature_count, SUM(total_usage) AS user_total
FROM user_usage_summary
GROUP BY user_id
ORDER BY user_total DESC;
```


## Validation queries

Run in Confluent Cloud Flink SQL:

```sql
-- Raw append stream
SELECT * FROM usage_events LIMIT 20;

-- Rehydrated current state
SELECT * FROM user_usage_summary ORDER BY total_usage DESC;

-- Per-user rollup
SELECT user_id, COUNT(*) AS feature_count, SUM(total_usage) AS user_total
FROM user_usage_summary
GROUP BY user_id
ORDER BY user_total DESC;
```


See [../README.md](../README.md) for expected results.


## Produce test data

```sh
source ../../../../set_env.sh
cd ../producers && uv sync
uv run produce_usage_events.py --count 30
uv run produce_usage_events.py --count 10 --with-duplicates
```

The `--with-duplicates` flag replays some `event_id` values to demonstrate dedup before aggregation.
