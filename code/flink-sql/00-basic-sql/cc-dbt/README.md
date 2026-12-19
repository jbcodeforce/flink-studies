# Employees Aggregation with dbt on Confluent Cloud

## Goal

Build the employee count with dbt models on Confluent Cloud, instead of raw Flink SQL statements.

## Status

12/18/2026: ready, generated from the `cc-flink` SQL with the dbt migration tool. Variant of Confluent Cloud, not a separate Flavor.

## Implementation approach

`models/raw/employees.sql` declares the table and `models/employee_count.sql` the aggregation. `deploy_manifest.json` lists the dbt statements; its `_noop` file entries are placeholders the dbt flow does not deploy as SQL files.

## How to run

* Deploy Flink Statements
```sh
cd code/flink-sql/00-basic-sql/cc-dbt
# --------------------------
# Adapt the dbt profile in dbt_project.yml
# The one used is named cc_flink
# Verify environment variables FLINK_API_KEY and FLINK_API_SECRET
printenv
# To access dbt cli
source ../../.venv/bin/activate

dbt run  # needs the cc_flink profile
```

* Output traces:
```sh
20:14:24  Concurrency: 4 threads (target='dev')
20:14:26  1 of 2 START sql streaming_table model j9r-kafka.employees ..................... [RUN]
20:15:14  1 of 2 OK created sql streaming_table model j9r-kafka.employees ................ [Phase.RUNNING in 48.20s]
20:15:14  2 of 2 START sql streaming_table model j9r-kafka.employee_count ................ [RUN]
20:15:31  2 of 2 OK created sql streaming_table model j9r-kafka.employee_count ........... [Phase.RUNNING in 16.50s]
```
* In Confluent Cloud the employees topic has 9 messages, and employee_count has 4 departments
* Clean:
```sh
make drop-tables                           # cleanup
```

The `cc_flink` profile comes from `dbt-confluent`; see [code/dbt/README.md](../../../dbt/README.md).

## How to validate

Query `employee_count` in the Confluent Cloud workspace and compare with [../README.md](../README.md#expected-results).
