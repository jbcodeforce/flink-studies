# Classical Rehydration — SaaS Usage

Rebuild current usage totals (flink state) from an append-only event sink log, then continue incremental processing.

## Flavors

- [cc-flink](./cc-flink/): Confluent Cloud Flink SQL
- [oss-flink](./oss-flink/): Apache Flink OSS, upsert into an Apache Iceberg table on local files

## Pattern

```
usage_events (append) → dedup by event_id → SUM(usage_count) → user_usage_summary (upsert, compact)
```

Rehydration occurs when the pipeline reads from `earliest-offset`: the full event log replays into the upsert sink, reconstructing per-key totals.

## Kafka topics

- `usage_events` — append usage event log

## Deploy

```sh
cd cc-flink
make sync && make deploy-ddl && make deploy-pipeline
```

## Produce test data

```sh
source ../../../../set_env.sh
cd ../producers && uv sync
uv run produce_usage_events.py --count 30
uv run produce_usage_events.py --count 10 --with-duplicates
```

The `--with-duplicates` flag replays some `event_id` values to demonstrate dedup before aggregation.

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

## Expected results

- `usage_events` contains one row per produced event (including duplicate `event_id` replays).
- `user_usage_summary` has one row per `(user_id, product_id, feature_id)` combination.
- Duplicate `event_id` rows do not double-count in `total_usage`.
- After stopping and redeploying the pipeline with `earliest-offset`, totals match a full replay of the log.

## Files

| File | Purpose |
|------|---------|
| `cc-flink/ddl.usage_events.sql` | Append source table (`key`, raw Kafka key, json-registry value) |
| `cc-flink/ddl.user_usage_summary.sql` | Upsert sink with compact policy |
| `cc-flink/dml.rehydrate_usage.sql` | Continuous rehydration pipeline |
| `producers/produce_usage_events.py` | Test event producer |
