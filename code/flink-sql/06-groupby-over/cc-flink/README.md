# OVER, LAG and LOCF on Confluent Cloud

## Goal

Run the OVER window, LAST_VALUE (last observation carried forward) and LAG examples of [../README.md](../README.md) on Confluent Cloud.

## Status

WIP. Requires a Confluent Cloud environment with a Flink compute pool. `deploy_manifest.json` and the Makefile are in place but the manifest has not been redeployed since the move to `cc-flink/`. `dml.previous_order_price.sql` is a plain `SELECT` on `examples.marketplace.orders`: run it in a workspace, it is part of the `pipeline` group but does not write to a table.

## Implementation approach

- `ddl.orders.sql`: append-only `d06_orders` source with a watermark on `order_ts` (OVER needs append-only input).
- `ddl.sensor_data.sql`: append-only `d06_sensor_data` telemetry with a watermark on `ts`.
- `ddl.locf_last_val.sql`: upsert sink `d06_locf_last_val`, keyed by `device_id`.
- `dml.insert_orders.sql`, `dml.insert_sensor_data.sql`: seed rows (group `data`).
- `dml.order_count_over_60s.sql`: CTAS into `d06_order_count_over_60s`, rolling count per customer over 60 seconds.
- `dml.locf_last_val.sql`: two-stage `LAST_VALUE` then `MAX` per device into `d06_locf_last_val`.
- `dml.previous_order_price.sql`: `LAG` of order id and price per customer.

Deployed with `deploy_manifest.json` (groups `ddl`, `data`, `pipeline`) through `tools.mk`; statement names start with `d06-`.

## How to run

Environment setup: [deployment/cc-terraform](../../../../deployment/cc-terraform/). Credentials in `~/.confluent/.env`.

```sh
cd code/flink-sql/06-groupby-over/cc-flink

make sync                  # once, install tools deps
make deploy-ddl
make deploy-data
make deploy-pipeline
make undeploy              # stop statements
make drop-tables           # drop the d06_ tables
```

## How to validate

```sql
SELECT * FROM d06_order_count_over_60s ORDER BY order_ts;
SELECT * FROM d06_locf_last_val;
```

Customer `101` produces rolling counts `1, 2, 4, 1, 2` (the 60 second window slides) and customer `102` a single `1`. Device `1` ends with `max_last_X = 12`, `max_last_Y = 20`, `max_of_last_values = 110`. Expected values are described in [../README.md](../README.md).
