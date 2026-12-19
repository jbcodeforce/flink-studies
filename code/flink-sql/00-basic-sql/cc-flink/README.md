# Employees Aggregation on Confluent Cloud

## Goal

Count employees per department with Flink SQL on Confluent Cloud, writing the result to an upsert Kafka topic.

## Status

12/18/2026 ready. Requires a Confluent Cloud environment with a Flink compute pool.

## Implementation approach

`ddl.employees.sql` creates the table, `insert_employees.sql` loads the CSV rows, and `dml.employee_count.sql` deduplicates and aggregates with a CTAS. Deployed with `deploy_manifest.json` (groups `ddl`, `data`, `pipeline`) through `tools.mk`; statement names start with `cc-flink-basic-`.

## How to run

Environment setup: [deployment/cc-terraform](../../../../deployment/cc-terraform/) (Kafka cluster, Schema Registry, Flink compute pool). Credentials in `~/.confluent/.env` (see [tools/README.md](../../tools/README.md)).

Deploy from [`deploy_manifest.json`](deploy_manifest.json) using shared [cc_deploy](../tools/cc_deploy/) tools:

```sh
cd code/flink-sql/00-basic-sql/cc-flink

make sync                  # once — install tools deps
make deploy                # ddl → data → pipeline
make undeploy              # stop statements + drop tables
```

Snapshot query on `employee_count` (bounded stream):

```sql
set 'sql.snapshot.mode' = 'now';
SELECT * FROM employee_count;
```

See [Confluent snapshot query docs](https://docs.confluent.io/cloud/current/flink/how-to-guides/run-snapshot-query.html).

## How to validate

Run the snapshot query shown above and compare with the expected counts in [../README.md](../README.md#expected-results).
