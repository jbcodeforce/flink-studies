# Employees Aggregation with dbt on Confluent Cloud

## Goal

Build the employee count with dbt models on Confluent Cloud, instead of raw Flink SQL statements.

## Status

Ready, generated from the `cc-flink` SQL with the dbt migration tool. Variant of Confluent Cloud, not a separate Flavor.

## Implementation approach

`models/raw/employees.sql` declares the table and `models/employee_count.sql` the aggregation. `deploy_manifest.json` lists the dbt statements; its `_noop` file entries are placeholders the dbt flow does not deploy as SQL files.

## How to run

```sh
cd code/flink-sql/00-basic-sql/cc-dbt
dbt run --profiles-dir . --project-dir .   # needs the cc_flink profile
make drop-tables                           # cleanup
```

The `cc_flink` profile comes from `dbt-confluent`; see [code/dbt/README.md](../../../dbt/README.md).

## How to validate

Query `employee_count` in the Confluent Cloud workspace and compare with [../README.md](../README.md#expected-results).
