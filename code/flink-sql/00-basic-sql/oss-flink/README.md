# Employees Aggregation on Apache Flink OSS

## Goal

Count employees per department with the Apache Flink SQL client on a local open source Flink cluster, in batch mode, from a CSV file.

## Status

Reviewed: 12/18/2026. Needs the Flink distribution described in [deployment/product-tar](../../../../deployment/product-tar/README.md).

## Implementation approach

Filesystem source and sink connectors. `init_session.sql` sets the catalog and database, `first_use_case.sql` holds the end-to-end statements, and `start_flink_oss.sh` starts the cluster.

## How to run

Run the commands from the `00-basic-sql/oss-flink` folder. The Flink Console is at [http://localhost:8081](http://localhost:8081)

```sh
make start
make sql
```

Once in Flink SQL session you can do step by step as below or run the first_use_case.sql

### step by step
```sh
show catalogs;
use catalog j9r_catalog;
show databases;
use j9r_db;
show tables;
show functions;
```

Should get an empty set. 

* Create the employee table:
```sql
CREATE TABLE employees (
    emp_id INT,
    name VARCHAR,
    dept_id INT
) WITH (
    'connector' = 'filesystem',
    'path' = '../data/employees.csv',
    'format' = 'csv'
);
```

* We can select some data from this table: 

```sql
SELECT * from employees WHERE dept_id = 102;
```

**Potential Error**:
* "The jobGraphFileName field must not be omitted or be null." This could be done because of running different version between client and cluster.

#### Deduplication

The csv data has two employee_id = 10. It is possible to apply the standard Top-1 pattern to remove the last record:
```sql
select *  FROM (
    SELECT 
        *,
        ROW_NUMBER() OVER (
            PARTITION BY emp_id 
            ORDER BY emp_id DESC
        ) AS row_num
    FROM employees
) WHERE row_num = 1;
```

Element 10 is present only one time. The total number of persons should be 15.

#### Aggregation

Count the  number of employees per department, with this query:

```sql
select dept_id, count(*) as employees_dept from employees group by dept_id;
```
The expected results are:

```sh
dept_id       employees_dept
    104            1
    103            4
    102            5
    101            5
```

The results are wrong, so we need to combine deduplication and aggregation using CTE. 

As we work from file content, which is bounded, we need to specify the runtime mode to be batch:

```sql
SET 'execution.runtime-mode' = 'batch';
```

To get the analytic results to external applications, we need to define a sink table, saved to file system for example:

```sql
CREATE TABLE department_counts (
    dept_id INT,
    emp_count BIGINT NOT NULL
) WITH ( 
    'connector' = 'filesystem',
    'path' = './data/dept_count',
    'format' = 'csv'
);
```
* Exit the shell

## First use case

See [./first_use_case.sql](./first_use_case.sql) for the end to end solution.
```sh
make first_uc
```

+---------+-----------+
| dept_id | emp_count |
+---------+-----------+
|     101 |         5 |
|     102 |         5 |
|     103 |         4 |
|     104 |         1 |
+---------+-----------+
4 rows in set (0.34 seconds)

The results are in tableau format with the log operation, the results are correct and visible in the `../data/dept_count` folder, as the SQL has a sink connector to filesystem.

## When needed, terminate the cluster
```sh
make stop
```

## How to validate

The expected counts are in [../README.md](../README.md#expected-results). The job writes its result to `./data/dept_count`.
