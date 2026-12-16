# Changelog Conversion on Confluent Cloud

## Goal

Convert a custom CDC op-code stream into a Flink updating table with `FROM_CHANGELOG`, aggregate it, then convert the result back to an explicit-op append stream with `TO_CHANGELOG`.

## Status

Ready. Requires a Confluent Cloud environment with a Flink compute pool and Schema Registry. Not re-deployed since the move to `cc-flink/`.

## Implementation approach

- DDL: `ddl.raw_orders.sql` (append, `op` column with `c`, `ub`, `ua`, `d`), `ddl.orders.sql` (upsert, key `order_id`), `ddl.order_count.sql` (aggregate by product), `ddl.fct_product_usage.sql` (append output with `op`).
- `dml.insert_raw_orders.sql` seeds 14 rows covering a full order lifecycle.
- `dml.pipeline_from_changelog.sql`: `FROM_CHANGELOG` maps `c`, `ub`, `ua`, `d` to INSERT, UPDATE_BEFORE, UPDATE_AFTER, DELETE into `d16_orders`.
- `dml.order_count.sql`: `SUM(quantity)` per `product_id`.
- `dml.pipeline_to_changelog.sql`: `TO_CHANGELOG` maps INSERT, UPDATE_AFTER, DELETE to `c`, `u`, `d` into `d16_fct_product_usage`.
- `deploy_manifest.json` groups `ddl`, `data`, `pipeline`; statement names start with `d16-`. The Makefile is one level up in [../Makefile](../Makefile) and delegates to the shared tools with this folder as `SQL_DIR`.

## How to run

Credentials and environment IDs come from `~/.confluent/.env` (variables listed in [../README.md](../README.md#prerequisites)).

```sh
cd code/flink-sql/16-changelog-conversion

make sync
make deploy          # ddl -> data -> pipeline
make undeploy
make drop-tables
```

## How to validate

```sql
SELECT * FROM d16_orders;
SELECT * FROM d16_order_count;
SELECT * FROM d16_fct_product_usage;
```

`d16_orders` must not contain `order_id = 1` (deleted), and must show the corrected price for `order_id = 3`. `d16_fct_product_usage` must contain a row with `op = 'd'` with a non-null value, unlike a Kafka tombstone. Screenshots: [../docs/d16_orders.png](../docs/d16_orders.png), [../docs/d16_fct_product_usage.png](../docs/d16_fct_product_usage.png).
