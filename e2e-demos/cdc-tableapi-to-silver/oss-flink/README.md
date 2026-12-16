# CDC Table API to silver – OSS Flink

## Goal

Run the same Debezium-mock pipeline (raw → silver → dim_account, fct_transactions) with local Kafka and OSS Flink (SQL client or Table API Java at [../table-api-java/](../table-api-java/)).

## Status

Ready. Local Kafka + Flink or OSS Flink on K8s.

## Implementation approach

- **No IaC in this folder.** Shared SQL and Java at root; [../run_tests.sh](../run_tests.sh) for validation.
- **Application logic:** [../sources/](../sources/), [../dimensions/](../dimensions/), [../facts/](../facts/), [../raw_topic_for_tests/](../raw_topic_for_tests/).

## How to run

From **demo root**: apply DDL/DML in Flink SQL client or run the Table API job; run run_tests.sh. See root [README.md](../README.md).

## How to validate

1. Wait 10 to 30 seconds after the pipeline runs so the raw rows reach `dim_account` and `fct_transactions`.
2. Run [../run_tests.sh](../run_tests.sh). It uses the validation SQL `validate_dim_account_1.sql` and `validate_fct_transactions_1.sql` (the same files as in [../cc-flink/tests/](../cc-flink/tests/)). Set `FLINK_VALIDATE_CMD` to a command that executes a SQL file against your Flink cluster, for example through the SQL client.
3. Expected: `dim_account: PASS` and `fct_transactions: PASS`. Run it before deploying the pipeline to see both fail, then again after to see them pass.
