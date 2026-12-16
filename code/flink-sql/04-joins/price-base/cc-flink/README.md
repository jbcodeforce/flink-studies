# Price at Deal Time on Confluent Cloud

## Goal

Maintain an upsert table of the currently valid base amount per product SKU and currency, re-evaluated as price list and base amount start and end dates pass, driven by a heartbeat stream instead of wall-clock functions.

## Status

WIP. Requires a Confluent Cloud environment with a Flink compute pool. `dml.insert_heartbeat_tick.sql` inserts a fixed timestamp (the `CURRENT_TIMESTAMP` version is commented out), so it must be edited and rerun to advance time.

## Implementation approach

- DDL for the Elastic Path source tables (`tcatalog`, `tpricelist`, `tsellingcontext`, `tsellingcontextcondition`, `tproductsku`, `tbaseamount`, `tpricelistassignment`), plus `heartbeat`, `base_amount_by_window`, `price_list_by_window`, `effective_sku_price` and `product_sku_price`.
- `dml.insert_t*.sql` seed the source tables.
- `dml.base_amount_by_window.sql` and `dml.price_list_by_window.sql` keep only the entries active at the heartbeat time.
- `dml.product_sku_price.sql` joins SKU, base amounts (via `CROSS JOIN UNNEST`) and price lists. `dml.effective_sku_price.sql` is the assignment-based variant.
- `deploy_manifest.json` groups `ddl`, `data`, `heartbeat`, `pipeline`; statement names start with `pb-`.

## How to run

Credentials and environment IDs come from `~/.confluent/.env`.

```sh
cd code/flink-sql/04-joins/price-base/cc-flink

make sync
make deploy              # ddl -> data -> heartbeat -> pipeline
make deploy-heartbeat    # one more tick, after editing the timestamp
make undeploy
make drop-tables
```

## How to validate

```sql
SELECT * FROM product_sku_price;
```

Only price list and base amount entries whose window contains the latest heartbeat must appear. After a heartbeat tick past an end date, the corresponding row must be retracted in the output topic. Diagram: [../docs/hb_approach.drawio.png](../docs/hb_approach.drawio.png).
