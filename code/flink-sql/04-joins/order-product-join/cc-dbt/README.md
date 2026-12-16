# Order-Product Join with dbt on Confluent Cloud

## Goal

Run the left join that enriches `d04_orders` with `d04_products` as a dbt streaming table model instead of a raw Flink SQL statement.

## Status

WIP. Requires a Confluent Cloud environment with a Flink compute pool and the `dbt-confluent` adapter. This is a variant of [../cc-flink](../cc-flink/), not a fourth Flavor. `deploy_manifest.json` lists the dbt-managed statement with the `_noop` placeholder file, and the model has not been run since the layout migration.

## Implementation approach

- dbt project `cc_dbt` ([dbt_project.yml](dbt_project.yml)), profile `cc_flink`.
- `models/sources.yaml` declares `d04_orders` and `d04_products`, which the `cc-flink` Flavor creates.
- `models/intermediates/enriched_orders/d04_enriched_orders.sql`: `streaming_table` materialization, upsert changelog, Avro Schema Registry key and value, left join with `STATE_TTL(o='2h', p='30d')`. It migrates `../cc-flink/dml.enriched_orders.sql`; `schema.yml` declares the columns.

## How to run

Prerequisites: a dbt profile `cc_flink` with credentials taken from `~/.confluent/.env`, and the source tables seeded by `../cc-flink` (`make deploy-ddls` and `make deploy-data`).

```sh
cd code/flink-sql/04-joins/order-product-join/cc-dbt
dbt run --select d04_enriched_orders
```

## How to validate

```sql
SELECT * FROM d04_enriched_orders LIMIT 10;
```

The output must match the table produced by `../cc-flink/dml.enriched_orders.sql`: one row per order, with `product_name = NULL` when the product is unknown. No dbt tests are defined yet (`tests/` is empty).
