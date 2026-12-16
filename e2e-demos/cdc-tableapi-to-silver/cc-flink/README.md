# CDC Table API to silver – Confluent Cloud

## Goal

Run the Debezium-mock pipeline (raw accounts/transactions → silver → dim_account, fct_transactions) on Confluent Cloud for Flink. Same pipeline as [../README.md](../README.md); deploy via Flink workspace or Confluent CLI.

## Status

WIP, not run end to end in this layout. Confluent Cloud with Kafka and Flink compute pool (or local Kafka + Flink with schema registry).

## Implementation approach

- **No IaC in this folder.** Use Confluent Cloud UI or Terraform from [deployment/cc-terraform](../../../deployment/cc-terraform/)
- **Application logic:** [src/cdc_tableapi_to_silver/](src/cdc_tableapi_to_silver/); shared at root: [../table-api-java/](../table-api-java/), [../raw_topic_for_tests/](../raw_topic_for_tests/). Run [../run_tests.sh](../run_tests.sh) for validation.

## How to run

From **demo root**: apply DDL/DML in order (raw → silver → dim/fact) in Flink workspace or via CLI. Insert test data from raw_topic_for_tests, run run_tests.sh. See root [README.md](../README.md).

## How to validate

Run the SQL in [`tests/`](tests/) (`validate_dim_account_1.sql`, `validate_fct_transactions_1.sql`, listed in `tests/test_definitions.yaml`) in the Flink workspace, after the Table API job has populated `dim_account` and `fct_transactions`. Not yet run end to end.

`deploy_manifest.json` (prefix `cts-`) deploys only the raw tables and test inserts from [../raw_topic_for_tests/](../raw_topic_for_tests/) (`make deploy`); the silver, dimension and fact layers are Table API code, not Flink SQL statements.
