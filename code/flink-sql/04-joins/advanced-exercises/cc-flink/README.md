# Advanced Join Exercises on Confluent Cloud

## Goal

Provide worked solutions for exercises 3 and above of [../README.md](../README.md): window aggregation after `CROSS JOIN UNNEST`, a temporal join with `product_details`, and a stream-to-stream CTAS join.

## Status

WIP. Requires a Confluent Cloud environment with a Flink compute pool and the `examples.marketplace` catalog. The SQL files read the `d04_orders` table, which is created by `../order-product-join`, so deploy that study first. The manifest has an empty `drop_tables`.

## Implementation approach

- `cc-3-avg-prod-volume-per-mn.sql`: CTAS `order_volumes`, unnests `product_ids`, temporal-joins `product_details` `FOR SYSTEM_TIME AS OF o.$rowtime`, averages the volume per window.
- `cc.customer_orders.sql`: CTAS `d04_customer_order_count`, tumbling one-minute window per customer.
- `cc_s2s_ctas_join-2.sql`: upsert CTAS `shipped_orders` joining orders and shipments.
- `deploy_manifest.json` has one `pipeline` group (statement names start with `ae-`) listing the three files. Deployed through the shared tools.

## How to run

Credentials and environment IDs come from `~/.confluent/.env`.

```sh
cd code/flink-sql/04-joins/advanced-exercises/cc-flink

make sync
make deploy-pipeline    # all three statements, or paste one file in a Workspace
make undeploy
```

Drop the created tables (`order_volumes`, `d04_customer_order_count`, `shipped_orders`) manually; the manifest does not list them.

## How to validate

```sql
SELECT * FROM order_volumes LIMIT 10;
SELECT * FROM d04_customer_order_count LIMIT 10;
SELECT * FROM shipped_orders LIMIT 10;
```

Each query must return rows once the `d04_orders` source has data and the windows close. Expected shapes are described exercise by exercise in [../README.md](../README.md).
