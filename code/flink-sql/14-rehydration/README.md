# Rehydration

Each pattern below is its own Study with a `cc-flink/` folder, shared `producers/`, and a README.

The rehydration pattern means rebuilding current state from an event log, CDC stream, or compacted Kafka topic, then resuming incremental processing. Confluent examples call out CDC rehydration as a common scenario, and also recommend compacted topics for current-state rehydration.

**Domain:** We use a SaaS product usage (users consuming features across a product catalog) as examples.

## Demonstrations

| Pattern | Folder | Summary |
|---------|--------|---------|
| Classical rehydration | [classical-rehydration/](classical-rehydration/) | Append `usage_events` log to dedup → aggregate → upsert `user_usage_summary` |
| Historical + fresh mix | [historical-fresh-mix/](historical-fresh-mix/) | Bulk `usage_snapshots` UNION ALL live `usage_events` → `unified_user_usage` (live wins) |

Those demonstrations were built with the help of LLM. 

### Classical Rehydratation

Rebuild keyed usage totals by replaying the append-only event log from the earliest offset. Duplicate `event_id` values are deduplicated before aggregation. The sink table uses upsert changelog mode with compact cleanup policy for current-state storage.

![](./classical-rehydration/docs/rehydration.drawio.png)


* [Classical rehydration on Confluent Cloud](./classical-rehydration/cc-flink/README.md)
* [Classical rehydration on Apache Flink](./classical-rehydration/oss-flink/README.md)

### Mixing historical data with fresh data

Combine a bulk historical snapshot export with a live usage stream. Rows tagged `live` override snapshot rows for the same `(user_id, product_id, feature_id)` key. Users without live events retain snapshot totals.

* [Historical and fresh union rehydration on Confluent Cloud](./historical-fresh-mix/cc-flink/README.md)
* [Historical and fresh union rehydration with  Apache Flink](./historical-fresh-mix/oss-flink/README.md)


## Related patterns elsewhere in the repo

- Changing a stateful statement without re-emitting history: [17-stateful-evolution](../17-stateful-evolution/README.md)
- Append → upsert dedup: [05-changelog](../05-changelog/README.md)
- CDC envelope dedup: [cdc-dedup-transform](../../../e2e-demos/cdc-dedup-transform/)
- Materialized table `START_MODE`: [13-materialized-table](../13-materialized-table/README.md)
