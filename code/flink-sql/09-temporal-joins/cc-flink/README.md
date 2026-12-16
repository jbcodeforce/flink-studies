# Temporal Join on Confluent Cloud

## Goal

Join `orders` to the versioned `currency_rates` table with `FOR SYSTEM_TIME AS OF orders.order_time` and observe how the result depends on which rates exist when the join runs.

## Status

WIP. Requires a Confluent Cloud environment with a Flink compute pool. `deploy_manifest.json` and the Makefile were added during the layout migration and not yet redeployed. Table names are not prefixed (`orders`, `currency_rates`), so they may clash with other tables in the same database; statement names start with `d09-`.

## Implementation approach

- `ddl.orders.sql`, `ddl.currency_rates.sql`: append sources with a 15 second watermark on the event time; `currency_rates` has primary key `currency`.
- `ddl.orders_with_curr_rate.sql`: sink table `orders_with_currency_rates`.
- `insert_orders.sql`, `insert_curr_rates_1.sql` (rates at 10:00), `insert_curr_rates_2.sql` (later rates, 10:15 to 10:20).
- `dml.temp_join.sql`: the temporal left join, with `usd_converted_amount = price * conversion_rate`.

Manifest groups: `ddl`, `data` (orders only), `rates-1`, `rates-2` (run by hand, not part of `deploy_all`), `pipeline`.

## How to run

Environment setup: [deployment/cc-terraform](../../../../deployment/cc-terraform/). Credentials in `~/.confluent/.env`.

```sh
cd code/flink-sql/09-temporal-joins/cc-flink

make sync
make deploy-ddl
make deploy-data           # orders
make deploy-pipeline       # join with no rates yet: conversion_rate is NULL
make deploy-rates-1        # no change while the join runs
make undeploy-pipeline && make deploy-pipeline    # rates now matched
make deploy-rates-2        # again, restart the join to see the new rates
make undeploy
make drop-tables
```

## How to validate

```sql
SELECT * FROM orders_with_currency_rates;
```

Before any rate the rows have a NULL `conversion_rate`. After `rates-1` and a restart each order gets the rate valid at its `order_time`. After `rates-2` and a restart the orders from 10:15 onwards use the newer rates. The step by step expected rows are in [../README.md](../README.md).
