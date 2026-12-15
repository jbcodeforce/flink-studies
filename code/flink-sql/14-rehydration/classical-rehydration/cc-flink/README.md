# Classical Rehydration on Confluent Cloud

## Goal

Stream append usage events into a compact upsert summary table. Replay from the earliest offset to rehydrate state after a deploy or restart.

## Status

12/14/2026 Ready. Requires a Confluent Cloud environment with a Flink compute pool. Not yet run end to end after the `cc-flink` rename.

## Implementation approach

- Flink SQL in this folder: `ddl.usage_events.sql` (append source, `earliest-offset`), `ddl.user_usage_summary.sql` (upsert sink, compact), `dml.rehydrate_usage.sql` (dedup by `event_id`, then `SUM`).
- Deployed with `deploy_manifest.json` through `tools.mk`. Statement names start with `cc-flink-classical-`.
- Test events come from [`../producers`](../producers/).

## How to run

```sh
source ../../../../set_env.sh      # Confluent Cloud credentials
make sync
make deploy-ddl                     # usage_events + user_usage_summary
make deploy-pipeline                # dml.rehydrate_usage.sql

cd ../producers && uv sync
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

See [../README.md](../README.md) for expected results.
