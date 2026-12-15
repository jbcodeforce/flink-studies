---
title: "Materialized Tables"
source: flink-studies/docs/coding/flink-sql-3.md
ingested:
tags: [flink, sql]
type: article
compiled: false
---

# Materialized Tables



???- info "Version"
    Updated 12/15/2026 - Fix typos and grammar

## Current Challenges

With Flink SQL statements, developers who need to update pipeline logic (e.g., changing a query) must perform a manual, error-prone process: they must stop the existing statement, create a new table with the updated query, manually manage stream offsets to prevent data loss, and migrate downstream consumers to the new topic. This process is largely incompatible with modern CI/CD and GitOps practices.

## Concepts

[Materialized Tables](https://nightlies.apache.org/flink/flink-docs-release-2.3/docs/sql/materialized-table/overview/) (MTs) help manage tables over the long term with an easier development lifecycle than traditional Flink tables. They are the recommended solution for creating permanent, evolving streaming pipelines. [Materialized Tables are also supported by Confluent Cloud](https://docs.confluent.io/cloud/current/flink/concepts/materialized-tables.html).

Materialized Tables include the following elements:

<figure markdown='span'>
![](./diagrams/MT-elements.drawio.png){ width=400 }
</figure>

* **Schema Definition:** derived or user-defined, in the same way as other Flink tables, via DDL, CTAS, or a dbt YAML schema.
* **Query Definition:** the business logic to process input data into the output table (DML or dbt model; statement sets are not supported).
* **Refresh Mode:** `FULL` (scheduled Flink batch job) or `CONTINUOUS` (a running Flink job that updates table contents). This setting is inferred from the data freshness configuration.
* **Data Freshness:** the maximum amount of time that MT content should lag behind updates to base tables. Defaults to 3 minutes for `CONTINUOUS` mode (= checkpoint interval) and 1 hour for `FULL` mode (batch schedule).
* **Start Mode:** controls reprocessing: resume from the previous job's position, process only new data, reprocess from the beginning, from a specific timestamp, or from a relative interval like `FROM_NOW('7' DAY)`.

In `CONTINUOUS` mode, query results are written to the materialized table continuously, while in `FULL` mode, query results overwrite the materialized table on each refresh.

Materialized Tables support in-place evolution via the `CREATE OR ALTER MATERIALIZED TABLE` command. This feature automates complex administrative tasks such as offset management and schema synchronization. Whenever a new MT definition is submitted, the control plane stops the system statement, performs the necessary evolutions, and starts a new system statement. Flink system statements are only visible via the REST API and Metrics API.

*Unlike a regular CREATE TABLE combined with an INSERT INTO statement, a materialized table is a single declarative object that owns both the table definition and the continuous query.*

* In `FULL` mode, a scheduler triggers a batch job to refresh the materialized table data.
* In `CONTINUOUS` mode, data freshness is converted into the checkpoint interval of the Flink streaming job.
* Materialized tables are defined like other Flink tables using the `MATERIALIZED` keyword (see the [syntax documentation](https://nightlies.apache.org/flink/flink-docs-release-2.3/docs/dev/table/materialized-table/statements/)) and use a CTAS structure:
    ```sql
    CREATE OR ALTER MATERIALIZED TABLE orders_table
    FRESHNESS = INTERVAL '10' SECOND
    START_MODE = RESUME_OR_FROM_BEGINNING
    REFRESH_MODE = CONTINUOUS
    AS SELECT * FROM kafka_catalog.db1.orders;
    ```
* Materialized tables use the same table properties and defaults as `CREATE TABLE` — including `changelog.mode` — and support the exact same `WITH` options.
* Use `CREATE OR ALTER MATERIALIZED TABLE` or `ALTER MATERIALIZED TABLE` to suspend, resume, and refresh the pipeline, manually trigger data refreshes, or modify the query definition. Users can control how much historical data is processed during updates by configuring the `START_MODE` parameter. In Confluent Cloud, the default `START_MODE` value is `RESUME_OR_FROM_BEGINNING`.
* In Apache Flink, `SUSPEND` requires setting the savepoint directory:
    ```sql
    SET 'execution.checkpointing.savepoint-dir' = 'file:///Users/jerome/Documents/Code/flink-studies/code/flink-sql/13-materialized-table/savepoints';

    ALTER MATERIALIZED TABLE continuous_users_shops SUSPEND;
    ```
* You can manually trigger a refresh:
    ```sql
    CREATE OR ALTER MATERIALIZED TABLE my_materialized_table REFRESH;
    ```
* `ALTER... AS` changes the table schema and then refreshes the data. Changing the schema typically means adding a new column with a default value. Changing the data type of a column requires dropping the MT and recreating it. In `FULL` mode without partitioning, the table is overwritten; with partitioning, it refreshes the latest partition. In `CONTINUOUS` mode, the new refresh job starts from the beginning (or configured start mode) and does not restore from the previous state.
* When running an `ALTER MATERIALIZED TABLE` statement that changes a `GROUP BY` or window definition in a stateful aggregation, the old aggregation state is discarded and new results are rebuilt from scratch. Users often expect continuity and are surprised by the reprocessing cost. Use `START_MODE = FROM_NOW` if the statement does not need historical recomputation.
* For stateless in-place migration, there is an impact depending on the configured `changelog.mode`: `upsert` produces zombie keys, `retract` emits inserts without deletes, and `append-only` produces duplicates.
* Use `SHOW CREATE MATERIALIZED TABLE <name>` to get the changelog mode (`upsert`, `retract`, `append-only`), the current query, and the `WITH` properties. Zombie/duplicate triage depends on knowing the changelog mode first. This command also displays `FRESHNESS` and `REFRESH_MODE` values.
* In Confluent Cloud, it is possible to convert an existing topic/table to a materialized table. If the table was created and updated by an existing Flink statement, that statement must be stopped first.
* A Service Account or User requires the `FlinkDeveloper` role on the compute pool, `ResourceOwner` on the Kafka cluster, and `DeveloperRead` on source topics.

### dbt support

Confluent dbt supports creating materialized tables using the `config()` macro to define MT parameters.

```sql
{{ config(
    materialized = 'materialized_table',
    start_mode='FROM_BEGINNING', 
    distributed_by={'columns': ['account_id'], 'buckets': 1},
    with= {
        'changelog.mode': 'upsert',
        'kafka.cleanup-policy': 'compact',
        'scan.bounded.mode': 'unbounded',
        'scan.startup.mode': 'earliest-offset',
        'key.format': 'avro-registry',
        'value.format': 'avro-registry',
        'value.fields-include': 'all'
    })
 }}


SELECT
  a.account_id, 
  a.customer_id, 
  a.account_type, 
  a.status AS account_status, 
  a.balance,
  COALESCE(t.txn_count, 0) AS txn_count,
  COALESCE(t.txn_total, 0) AS txn_total,
  t.last_transacted_at
FROM {{ ref('src_accounts') }} a
LEFT JOIN (
  SELECT 
    account_id, 
    COUNT(*) AS txn_count, 
    SUM(amount) AS txn_total,
     MAX(transacted_at) AS last_transacted_at
  FROM {{ ref('dim_transactions') }}
  GROUP BY account_id
  ) t
ON a.account_id = t.account_id
WHERE a.account_type = 'CHECKING'
```

[Read more about dbt here.](./dbt.md)

## Architecture

The SQL Gateway is a key component for managing the lifecycle of materialized tables. It includes a workflow scheduler to manage periodic refresh jobs.

![](https://nightlies.apache.org/flink/flink-docs-release-2.2/fig/materialized-table-architecture.svg)

For Confluent Cloud, MTs use exactly the same RBAC model as other Flink statements, including the Flink roles and the required Kafka and/or Schema Registry roles. If a user adds a projection to their query, Flink automatically evolves the schema in Schema Registry for the sink table/topic. If there is a failure during an evolution, the MT transitions to `FAILED` and does not roll back to the previous state.

## Limitations

* **No Statement Sets**: Materialized tables cannot be grouped or used within Flink statement sets.
* **Not Idempotent**: Running a `CREATE OR ALTER` command on a materialized table always triggers a new evolution and **discards state**, even if the query logic has not changed. State is rebuilt from the source.
* **No Direct Topic Overlay**: Users cannot define a materialized table directly over an existing Kafka topic; a new MT must be defined to query and process data from that topic.
* **No Automatic Change Detection**: Neither materialized tables nor statements automatically detect changes to upstream dependencies (such as an upstream schema change); an evolution must be explicitly triggered using `CREATE OR ALTER MATERIALIZED TABLE`.
* **Duplicates on Append Sinks**: During reprocessing, append-only sinks will **receive duplicates**.
* **Confluent Cloud System Statements**: While standard statement capabilities (Query Profiler, Billing, Metrics API) are available for MTs, system statements are only visible via the REST API and Metrics API, and users cannot directly control them.

## CI/CD considerations

* `CREATE OR ALTER MATERIALIZED TABLE` in CI/CD without a change-detection gate will trigger an MT migration. It is strongly recommended to add a pre-deployment gate using a SHA or git-diff check before executing `CREATE OR ALTER MATERIALIZED TABLE`. When idempotency is supported, this restriction may change.
* When deploying MTs in the same compute pool, since all MTs are mutable, any Flink developer with pool access can modify them. It may be better to use one compute pool per MT to enforce a stronger isolation boundary.

## Monitoring

Confluent Cloud offers a dedicated view under **Flink / Materialized Tables** allowing users to select a table and inspect its metrics. Materialized table metrics are also accessible via the REST API.

Flink statement and materialized table metrics both contribute to compute pool metrics. Materialized table metrics do not appear as statement-level metrics: the metric `num_records_in` at the compute pool level represents total throughput. When aggregated by statement name, it reflects only statement-related throughput and excludes materialized tables.

The Metrics API uses the following identifiers: compute pool, statement name+UID, and materialized table name+UID+version.

## Demonstrations

* [See the 13-materialized-table folder](https://github.com/jbcodeforce/flink-studies/tree/master/code/flink-sql/13-materialized-table) in this repository for Apache Flink and Confluent Cloud demonstrations. The demonstration presents a classic join on raw data to build a simple dimension table. This executes a Flink DDL statement to create the table, provisions the topic and schema, and starts a background Flink system statement that is not directly listed in the standard Confluent Cloud statements list.
<figure markdown='span'>
![](./diagrams/cdc_2_MT.drawio.png)
</figure>
* In Confluent Cloud, navigate to the **Materialized Tables** tab and create the new table.
<figure markdown='span'>
![](./images/create-materialized-table.png)
</figure>

* Looking at the table definition via `SHOW CREATE MATERIALIZED TABLE`, we see:

    ```sql
    CREATE OR ALTER MATERIALIZED TABLE `j9r-env`.`j9r-kafka`.`orders_with_customer_details` (
        `order_id` VARCHAR(2147483647) NOT NULL,
        `name` VARCHAR(2147483647) NOT NULL,
        `address` VARCHAR(2147483647) NOT NULL,
        `postcode` VARCHAR(2147483647) NOT NULL,
        `city` VARCHAR(2147483647) NOT NULL
    )
    DISTRIBUTED INTO 6 BUCKETS
    WITH (
        'changelog.mode' = 'append',
        'connector' = 'confluent',
        'kafka.retention.time' = '0 ms',
        'scan.bounded.mode' = 'unbounded',
        'scan.startup.mode' = 'earliest-offset',
        'value.format' = 'avro-registry'
    )
    START_MODE = RESUME_OR_FROM_BEGINNING
    FRESHNESS = INTERVAL '1' MINUTE
    REFRESH_MODE = CONTINUOUS
    AS SELECT `orders`.`order_id`, `customers`.`name`, `customers`.`address`, `customers`.`postcode`, `customers`.`city`
    FROM `examples`.`marketplace`.`orders`
    INNER JOIN `examples`.`marketplace`.`customers` FOR SYSTEM_TIME AS OF `orders`.`$rowtime` ON `orders`.`customer_id` = `examples`.`marketplace`.`customers`.`customer_id`
    ```

* Topic is created with key, value records:
<figure markdown='span'>
![](./images/mt-topic-content.png)
</figure>

* Schemas are created too:
<figure markdown='span'>
![](./images/mt-schemas.png)
</figure>
* And the table is visible in the **Flink / Materialized Tables** view:
<figure markdown='span'>
![](./images/mt-view.png)
</figure>

* From this view, you can suspend, resume, or delete the MT.
* The History view of an MT displays differences between query versions:
<figure markdown='span'>
![](./images/MT-diff.png)
</figure>

### Change source topic schema
 
To demonstrate how to handle source schema changes with controlled records, see the [flink-sql/13-materialized-table/cc](https://github.com/jbcodeforce/flink-studies/tree/master/code/flink-sql/13-materialized-table/cc) folder with a Kafka producer and materialized table.

### Other demos

* [Streamhouse demonstration with customer 360 profile](https://github.com/jbcodeforce/stream_house_c360_demo): an end-to-end demonstration of Streamhouse architecture with Materialized Tables created with Confluent dbt.

### FAQs

???+ question "Do Materialized Tables support custom watermark columns?"
    Yes, just like other Flink tables:

    ```sql
    CREATE OR ALTER MATERIALIZED TABLE dim_car_rides (
        driver_id STRING NOT NULL,
        total_rides BIGINT,
        total_distance DOUBLE,
        total_fare DOUBLE,
        event_ts TIMESTAMP_LTZ(3),
        WATERMARK FOR event_ts AS event_ts - INTERVAL '5' MINUTE
    )
    FRESHNESS = INTERVAL '1' MINUTE
    REFRESH_MODE = CONTINUOUS
    AS SELECT ...;
    ```

    The watermark strategy is separate from the freshness interval and allows downstream queries or MT definitions to perform windowed aggregations based on event time.

???+ info "What happens on failure and restart?"
    If the MT does not have a DLQ (Dead Letter Queue) and encounters a deserialization error on the source topic, resubmitting the statement without changes will cause the MT to resume from the last successful checkpoint (when `START_MODE = RESUME_OR_FROM_BEGINNING` is set). Like any Flink statement, it loads the latest schema definition from Schema Registry, allowing a new schema version with a default value to successfully process previously poisoned records.

???+ question "Why are old records still visible after updating table logic?"
    When `changelog.mode` is set to `upsert` or `retract`, the Flink state is discarded upon `ALTER`. Because the new job has no memory of previous keys, no `DELETE` or tombstone messages are emitted for removed keys. These old records remain as "zombies" in the output topic.

???+ info "Terraform `confluent_flink_materialized_table` resource"
    When using Terraform to define an MT, `CREATE OR ALTER MATERIALIZED TABLE` is not idempotent: every invocation triggers a migration regardless of whether content changed or not. Teams should implement an external change-detection gate in CI/CD before running Terraform.

???- question "How are stateful aggregations updated?"
    If the MT query contains stateful operations (such as windowing or `GROUP BY`), modifying the query discards the previous state and forces reprocessing from the beginning (unless `START_MODE = FROM_NOW` is explicitly configured, which starts with empty state from current offsets).

???+ question "Why can a user query an MT with `SELECT *`, but a downstream consumer application sees no records?"
    The user likely has the `FlinkDeveloper` role allowing SQL queries within Confluent Cloud, but downstream consumer applications read directly from the underlying Kafka topic and require the `DeveloperRead` role (or appropriate Kafka ACLs) on that topic.