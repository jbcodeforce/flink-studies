# Qlik CDC dedup & transform – Confluent Cloud

## Goal

Run the Qlik CDC pipeline on Confluent Cloud: raw CDC envelope → filter/dedup (src_customers) → business validation and dimension/fact tables → S3/Iceberg sink. Demonstrates REFRESH/INSERT/UPDATE/DELETE handling, DLQ, and delete propagation.

## Status

WIP, not run end to end in this layout. Requires Confluent Cloud (Kafka, Schema Registry, Flink compute pool). Optional: Terraform in `IaC/` for provisioning.

## Implementation approach

- **IaC:** Terraform in `IaC/` for Confluent Cloud resources (see `IaC/README.md` or root README). Can also use Flink SQL Workspace and Confluent CLI without Terraform.
- **Application logic:** Flink SQL in `customers/` (src_customers, dim_groups, fact_customers with sql-scripts and Makefiles). Test raw table and insert data in `raw_topic_for_tests/`. Deploy via Makefiles or copy-paste in Flink Workspace.

## How to run

### Prerequisites

Confluent Cloud environment, Flink compute pool. Confluent CLI optional for Makefile-based deployment.

### Steps

1. **Create raw CDC table and test data:** From `cc-flink/raw_topic_for_tests/`, run DDL (`ddl.cdc_raw_table.sql`) in Flink Workspace or `make create_raw_table`, then insert test data (`insert_raw_test_data.sql` or `make insert_raw_data`).
2. **Deploy pipeline:** Under `cc-flink/customers/src_customers`, run DDL and DML (Makefile or Workspace). Then deploy `customers/dim_groups` and `customers/fact_customers` in order.
3. **Validate:** Run validation SQL from the `customers` subfolders or root README.

Full pipeline logic and SQL examples: see root [README.md](../README.md).

## How to validate

Query the output tables in the Flink workspace (`SELECT * FROM src_customers;`, `dim_groups`, `fact_customers`) and compare with the expected REFRESH/INSERT/UPDATE/DELETE handling in the root [README.md](../README.md). Not yet run end to end from `deploy_manifest.json`.

The manifest (`deploy_manifest.json`, statement prefix `cdt-`) lists the DDL, test data and pipeline DML so `make deploy` / `make undeploy` work through `tools.mk`. The per-table Makefiles under `customers/` are legacy and depend on a `common.mk` that is not in the repository.
