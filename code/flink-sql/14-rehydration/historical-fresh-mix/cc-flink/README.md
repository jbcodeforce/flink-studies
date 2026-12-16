# Historical + Fresh Mix on Confluent Cloud

## Goal

Merge bulk historical usage snapshots with a live usage stream. Live rows take precedence for the same key.

## Status

Requires a Confluent Cloud environment with a Flink compute pool.

## Implementation approach

- Flink SQL in this folder: `ddl.usage_snapshots.sql`, `ddl.usage_events.sql`, `ddl.unified_user_usage.sql` (upsert sink) and `dml.mix_usage.sql` (`UNION ALL`, then `ROW_NUMBER` with live winning).
- Deployed with `deploy_manifest.json` through `tools.mk`. Statement names start with `cc-flink-mix-`.
- Test data comes from [`../producers`](../producers/).

### Files

| File | Purpose |
|------|---------|
| `cc-flink/ddl.usage_snapshots.sql` | Historical bulk source |
| `cc-flink/ddl.usage_events.sql` | Live append source |
| `cc-flink/ddl.unified_user_usage.sql` | Unified upsert sink |
| `cc-flink/dml.mix_usage.sql` | UNION ALL + live-wins dedup pipeline |
| `producers/produce_usage_snapshots.py` | Bulk snapshot producer |
| `producers/produce_usage_events.py` | Live event producer |


## How to run

```sh
source ../../../../set_env.sh      # Confluent Cloud credentials
make sync
make deploy-ddl                     # usage_snapshots, usage_events, unified_user_usage
make deploy-pipeline                # dml.mix_usage.sql

cd ../producers && uv sync
uv run produce_usage_snapshots.py --count 450 --interval 0   # snapshots first
uv run produce_usage_events.py --count 15                    # then live events
```

Teardown: `make undeploy-pipeline && make drop-tables`. Both demos in this folder define `usage_events`, so drop tables before deploying the other one.


## How to validate

```sql
SELECT source_type, COUNT(*) FROM unified_user_usage GROUP BY source_type;

SELECT user_id, product_id, feature_id, usage_count, source_type
FROM unified_user_usage
WHERE user_id IN ('user_001', 'user_002', 'user_010')
ORDER BY user_id, product_id, feature_id;
```

After snapshots only, every row has `source_type = 'snapshot'`. After live events for `user_001` to `user_005`, those keys flip to `live`. See [../README.md](../README.md) for the full list.
