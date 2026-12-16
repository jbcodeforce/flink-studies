# Classical Rehydration — SaaS Usage

Rebuild current usage totals (flink state) from an append-only event sink log, then continue incremental processing.

## Flavors

- [cc-flink](./cc-flink/README.md): Confluent Cloud Flink SQL
- [oss-flink](./oss-flink/README.md): CSV read in one Apache Flink OSS catalog, append, then upsert into an Apache Iceberg table on local files
 with Hadoop catalog.
 
## TO DO

* [ ] cp-flink flavor with CMF manifests
* 

## Pattern

```
usage_events (append) → dedup by event_id → SUM(usage_count) → user_usage_summary (upsert, compact)
```

Rehydration occurs when the pipeline reads from `earliest-offset`: the full event log replays into the upsert sink, reconstructing per-key totals.

### Confluent Cloud
Use Kafka topics `usage_events` — append usage event log

### Apache Flink
Use CSV files as input and then Iceberg tables as sink.


## Expected results

- `usage_events` contains one row per produced event (including duplicate `event_id` replays).
- `user_usage_summary` has one row per `(user_id, product_id, feature_id)` combination.
- Duplicate `event_id` rows do not double-count in `total_usage`.
- After stopping and redeploying the pipeline with `earliest-offset`, totals match a full replay of the log.

