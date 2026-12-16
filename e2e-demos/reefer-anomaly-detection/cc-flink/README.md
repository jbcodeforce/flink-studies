# Reefer Anomaly Detection — Confluent Cloud

## Goal

Deploy Flink SQL on Confluent Cloud for the `reefer-sensors` stream and downstream processing.

## Status

WIP, scaffold. DDL and pipeline stubs follow CC Flink SQL conventions. Requires a Confluent Cloud environment; not run end to end.

## Implementation approach

- Flink SQL files in this folder (`ddl.*.sql`, `dml.*.sql`)
- Deployment via [code/flink-sql/tools](../../../code/flink-sql/tools/) (`deploy_manifest.json`, statement prefix `rad-`, `make deploy-*` through `tools.mk`)

## Prerequisites

- Confluent Cloud environment with Flink compute pool
- Credentials in `~/.confluent/.env` (see tools README)

## How to run

```bash
make sync
make deploy-ddl
make deploy-pipeline

# Teardown
make undeploy
make drop-tables
```

## Test queries

After deploying and producing data:

```sql
SELECT * FROM reefer_sensor LIMIT 10;
```

## Troubleshooting

See [assistants/jump_start_demo/reference/confluent-flink-sql.md](../../../assistants/jump_start_demo/reference/confluent-flink-sql.md).

## How to validate

Run the test query shown above once data flows into `reefer-sensors`. The manifest uses the statement prefix `rad-`. Not yet run end to end.
