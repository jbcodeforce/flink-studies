# Tumbling and Hopping Windows on Confluent Cloud

## Goal

Count unique orders per one-minute tumbling window on the Confluent Cloud `examples.marketplace.orders` sample table.

## Status

WIP. Requires a Confluent Cloud environment with a Flink compute pool and the `examples` catalog. The two SQL files are meant to be pasted in a Workspace; there is no `deploy_manifest.json` or Makefile yet.

## Implementation approach

- `create_unique_oder.sql`: CTAS `unique_orders` that deduplicates `examples.marketplace.orders` with `ROW_NUMBER() ... ORDER BY $rowtime` and a one-hour state TTL.
- `order_per_minute.sql`: `TUMBLE` over `$rowtime`, 1 minute, grouped by `window_start`, `window_end`, `window_time`, counting distinct `order_id`.
- The hopping window variant (10 minute window, 5 minute slide) is described in [../README.md](../README.md). Other windowing sub-studies are in sibling folders `../grouping_messages` and `../tumble_then_hop_rolling`.

## How to run

1. Open a Flink SQL Workspace on the compute pool and select the environment and cluster as catalog and database.
2. Run `create_unique_oder.sql`, a continuous statement named `unique-orders-maintenance`.
3. Run `order_per_minute.sql`.
4. Stop the statement and drop the table when done:

```sql
DROP TABLE unique_orders;
```

## How to validate

The `order_per_minute.sql` query returns one row per minute with `window_time` on a minute boundary and a `num_orders` count that is roughly stable (the marketplace generator is steady). Each `order_id` is counted once even if the source emits duplicates.
