# Employees Aggregation: Flink SQL Basics

Count the number of employees per department from a CSV of 15 records, which contains one duplicated employee. The same problem runs on each Flavor.

Based on the [Apache Flink 2.1 SQL getting started](https://nightlies.apache.org/flink/flink-docs-release-2.1/docs/dev/table/sql/gettingstarted/). Data: [data/employees.csv](./data/employees.csv).

Reviewed: 12/18/2026

## Flavors

- [oss-flink](./oss-flink/): local Apache Flink cluster with the SQL client, batch mode
- [cc-flink](./cc-flink/): Confluent Cloud for Apache Flink, deployed with `deploy_manifest.json`
- [cc-dbt](./cc-dbt/): the same pipeline as dbt models on Confluent Cloud (Variant)
- [cp-flink](./cp-flink/): Confluent Platform for Flink on Kubernetes

## Deduplication

The CSV has two records with `emp_id` 10. The standard Top-1 pattern keeps one:

```sql
SELECT * FROM (
    SELECT *,
           ROW_NUMBER() OVER (PARTITION BY emp_id ORDER BY emp_id DESC) AS row_num
    FROM employees
) WHERE row_num = 1;
```

## Aggregation

A plain `SELECT dept_id, COUNT(*) AS employees_dept FROM employees GROUP BY dept_id` counts the duplicate twice. Combine deduplication and aggregation in a CTE, as `dml.employee_count.sql` and `oss-flink/first_use_case.sql` do. The OSS source is bounded, so set batch mode first: `SET 'execution.runtime-mode' = 'batch';`.

## Expected results

```
dept_id   emp_count
    101           5
    102           5
    103           4
    104           1
```

## History

- Created from Flink Study 2021; updated 1/2025, 12/2025 and 2/2026.
- 06/2026: aligned with the tools and the folder organization.
- 09/2026: deduplication example moved to [02-deduplication](../02-deduplication/); `cc-dbt` migrated automatically.
- 12/2026: standard layout: one README per Flavor, customers example moved to [02-deduplication/basic-dedup](../02-deduplication/basic-dedup/README.md).
