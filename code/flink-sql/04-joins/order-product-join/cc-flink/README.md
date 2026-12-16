# Order-Product Join on Confluent Cloud

## Goal

Enrich a high-velocity `d04_orders` stream with the slowly changing `d04_products` table using inner and left joins, state TTL hints and an upsert CTAS sink.

## Status

Ready. Requires a Confluent Cloud environment with a Flink compute pool and Schema Registry. Not re-deployed since the study layout migration. This study provides `d04_order_product_join`, read by `../../temporal-join` and `../../advanced-exercises`.

## Implementation approach

- DDL: `ddl.orders.sql`, `ddl.products.sql` (no watermark), `ddl.orders_wm.sql`, `ddl.products_wm.sql` (watermark variants, group `ddls_wm`), `ddl.enriched_orders.sql`.
- Data: `dml.insert_orders.sql`, `dml.insert_products.sql`.
- `dml.order_product_join.sql`: inner join CTAS into `d04_order_product_join`.
- `dml.ord_prod_left_join.sql`: left join variant.
- `dml.enriched_orders.sql`: left join with `STATE_TTL(o='2h', p='30d')` into `d04_enriched_orders`.
- `deploy_manifest.json` groups `ddl`, `ddls`, `ddls_wm`, `data`, `pipeline`, `op_join_1`, `op_left_join`; statement names start with `opj-`.
- The dbt variant of `dml.enriched_orders.sql` is in [../cc-dbt](../cc-dbt/).

## How to run

Credentials and environment IDs come from `~/.confluent/.env`.

```sh
cd code/flink-sql/04-joins/order-product-join/cc-flink

make sync
make deploy-ddls          # orders and products tables
make deploy-data
make deploy-op_join_1     # inner join, or: make deploy-op_left_join
make undeploy
make drop-tables
```

For the `enriched_orders` pipeline, run `make deploy-ddl` (creates the sink table too) instead of `deploy-ddls`, then `make deploy-pipeline`.

## How to validate

```sql
SELECT * FROM d04_order_product_join LIMIT 10;
SELECT * FROM d04_enriched_orders LIMIT 10;
```

The inner join must return only orders whose `product_id` exists in `d04_products`; the left join and `d04_enriched_orders` must also return the other orders, with `product_name = NULL`. See [../README.md](../README.md#expected-results).
