# CDC transaction processing - Confluent Cloud

## Goal

Run the transaction CDC pipeline on Confluent Cloud: RDS Postgres, Debezium v2 connector, Flink SQL (decoding, deduplication, sliding-window aggregations, enrichment, ML scoring) and Tableflow to Iceberg. The business story is in the root [README.md](../README.md).

## Status

WIP. Requires a Confluent Cloud environment plus AWS (RDS, S3, Glue). Not run end to end from this layout. This folder currently holds no deployable Flink SQL files: `deploy_manifest.json` has empty groups, and the SQL referenced by the root README (`sources/`, `dimensions/`) is not in the repository.

## Implementation approach

- **IaC:** Terraform in [IaC/](IaC/) for AWS (RDS, S3, Glue) and Confluent Cloud (Kafka, connectors, Flink compute pool, ML inference).
- **Application logic:** the Flink SQL patterns (Debezium decoding, dedup, metadata, delete propagation, sliding windows) are documented in [cc-flink-sql/README.md](cc-flink-sql/README.md).
- **Deployment:** `deploy_manifest.json` (statement prefix `cct-`) and the `tools.mk` Makefile are in place; add DDL/DML files and register them in the manifest groups `ddl`, `data`, `pipeline`.

## How to run

1. Copy `IaC/terraform.tfvars.example` to `IaC/terraform.tfvars`, set the values, then `terraform init && terraform apply` from `IaC/` (see [IaC/README.md](IaC/README.md) and [IaC/NETWORKING.md](IaC/NETWORKING.md)).
2. Check the CDC connector with `IaC/verify-cdc-setup.sh`.
3. Deploy the Flink statements: `make deploy` once SQL files are registered in the manifest.

Credentials stay in `~/.confluent/.env`.

## How to validate

Follow [IaC/CDC_TROUBLESHOOTING.md](IaC/CDC_TROUBLESHOOTING.md) for the CDC side, then query the aggregation and enriched-transaction tables in the Flink workspace and check the Iceberg tables through Athena (see the root README).
