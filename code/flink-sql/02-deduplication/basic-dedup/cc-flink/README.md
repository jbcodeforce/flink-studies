# Basic Deduplication on Confluent Cloud

## Goal

Deduplicate an append `customers` table with `ROW_NUMBER()` into an upsert table, then observe the tombstone and run a snapshot query.

## Status

Ready. Requires a Confluent Cloud environment with a Flink compute pool.

## Implementation approach

`ddl.customers.sql` creates the append table, `insert_customers.sql` loads rows including two for CUST_01, and `dml.dedup_customers.sql` is the CTAS that keeps the latest record per key. Deployed with `deploy_manifest.json` through `tools.mk`, statement names start with `cc-flink-basic-`. [IaC/](./IaC/) deploys the same three statements with Terraform.

## How to run

```sh
source ../../../../set_env.sh   # Confluent Cloud credentials
make sync
make deploy                      # ddl, data, then pipeline
```

Teardown: `make undeploy && make drop-tables`. For Terraform, see [IaC/README.md](./IaC/README.md).

## How to validate

Run `select * from dedup_customers` in the workspace: CUST_01 appears once, with the latest address. The tombstone and snapshot steps are in [../README.md](../README.md).
