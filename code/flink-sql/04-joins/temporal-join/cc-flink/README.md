# Interval Join of Orders and Shipments on Confluent Cloud

## Goal

Emit shipments that arrive within two days of their order with an interval join, and observe how watermarks bound join state.

## Status

Ready, with a prerequisite. Requires a Confluent Cloud environment with a Flink compute pool, and `d04_order_product_join` from `../../order-product-join/cc-flink`.

## Implementation approach

- `ddl.orders_wm.sql` and `ddl.products_wm.sql`: watermarked order and product tables. `ddl.shipments.sql`: shipments with a watermark.
- `dml.insert_shipments.sql` seeds the shipments; some fall outside the two-day bound.
- `dml.temporal_join.sql`: inner join of `d04_order_product_join` and `d04_shipments` with `s.ship_ts_raw BETWEEN o.order_ts_raw AND o.order_ts_raw + INTERVAL '2' DAY`, plus `TIMESTAMPDIFF(HOUR, ...)`.
- `deploy_manifest.json` groups `ddl`, `data`, `pipeline`; statement names start with `tj-`.

## How to run

Credentials and environment IDs come from `~/.confluent/.env`.

```sh
cd code/flink-sql/04-joins/order-product-join/cc-flink
make sync && make deploy-ddls && make deploy-data && make deploy-op_join_1

cd ../../temporal-join/cc-flink
make deploy           # ddl -> data -> pipeline
make undeploy
make drop-tables
```

## How to validate

The join must emit 8 of the 10 shipments: orders 9 and 10 have shipments later than two days and are excluded. `hr_to_ship` must be between 0 and 48. See Expected Results and Watermark Behaviour in [../README.md](../README.md).
