---
title: "Job Lifecycle & State Management (App Owners + Platform)"
source: flink-studies/docs/cookbook/job_lifecycle.md
ingested:
tags: [flink, cookbook, operations]
type: article
compiled: false
---
# Job Lifecycle & State Management (App Owners + Platform)

???- info "Version"
    Updated 12/15/2026 - Fix typos and grammar

## 1- Deploying New Jobs

This section covers deploying new Flink jobs and applications.

#### Context

There are two main types of Flink applications to consider for deployment:

* Packaged Java/Python applications (DataStream API or Table API)
* SQL DDL/DML statements or equivalent dbt models

The deployment process differs depending on the target platform:

* Confluent Cloud for Flink
* Confluent Managed Flink (CMF)
* Open-source Apache Flink

To provide context for the examples in this chapter, we use the following standard Flink pipeline structure:
<figure markdown='span'>
![](./diagrams/raw-to-sink.drawio.png)
<caption>Figure 1: Example pipeline structure</caption>
</figure>

1. A CDC connector populates raw topics, deployed using Infrastructure as Code (IaC) and GitOps best practices.
1. A first layer of Flink statements processes raw data into a silver layer. These statements read upsert/retract changelogs and emit append or upsert changelogs, performing extraction, transformation, and filtering (typically stateless).
1. A second processing layer builds dimensions and facts by consuming from the silver layer, incorporating stateful operations such as joins, windowed aggregations, `GROUP BY`, or Complex Event Processing (CEP).
1. Downstream consumers read from the final sinks: upsert connectors, idempotent consumers, and non-idempotent consumers.

In this pipeline architecture, new jobs are deployed from **left to right**, as source tables and upstream topics must exist before downstream statements can start.

In the Apache Flink DataStream approach, multiple pipeline stages can be combined into a single application. The application logic is packaged into a JAR and deployed to replace the previous version. The internal construct may use statement sets or multiple sinks to publish to several output topics.

<figure markdown='span'>
![](./diagrams/java-raw-to-sink.drawio.png)
<caption>Figure 2: Flink Job Application</caption>
</figure>

### 1.1 Packaged Java or Python Application Deployment (OSS or CMF)

#### Context

Packaged Java applications are deployed similarly in open-source Flink and Confluent Managed Flink (CMF). Existing DataStream applications run consistently across both environments.

Applications are configured via YAML manifests and deployed within designated environments.

#### Procedure

1. Package the application as a JAR (for Java) or ZIP archive (for Python).
1. Deploy the package using the CLI or a Kubernetes/CMF YAML manifest.

For Table API applications, executing the application submits the job graph to a remote JobManager, typically orchestrated by a CI/CD pipeline.

### 1.2 SQL Query Deployment on Apache Flink or CMF

#### Context
Deploying SQL queries and pipelines to Apache Flink or CMF.

#### Preconditions / Checklist

* Access to the Kafka cluster
* Required RBAC permissions to deploy statements/jobs
* Flink SQL Gateway deployed
* Access to the CMF REST endpoint (e.g., `http://localhost:8084/cmf/api/v1/environments`)
* A target environment is created (see [Create an Environment for Flink](../coding/k8s-deploy.md#4-create-an-environment-for-flink))
* A SQL Catalog is defined (see [Define a SQL Catalog](../coding/k8s-deploy.md#5-define-a-sql-catalog))

#### Procedure

* Define a database: Databases are created within a catalog and reference a Kafka cluster (see the [Confluent documentation on creating databases](https://docs.confluent.io/platform/current/flink/configure/catalog.html#create-a-database)).

#### Gotchas

* For end-to-end validation of CP Flink with the employee demo, see [code/flink-sql/00-basic-sql](https://github.com/jbcodeforce/flink-studies/tree/master/code/flink-sql/00-basic-sql#readme.md#confluent-platform-for-flink-on-kubernetes) and run `cp_flink_employees_demo.py`.
* See the how-to guide on [resolving common query problems](https://docs.confluent.io/cloud/current/flink/how-to-guides/resolve-common-query-problems.html).

## 3- Upgrading Jobs Safely

Query evolution is a critical operational topic for any stream processing architecture. Once a Flink query is deployed and runs continuously, how do we update it to fix bugs or adapt to schema changes?

Introduced in Flink 2.3, [Materialized Tables](../coding/flink-sql-3.md#materialized-tables) help manage tables over the long term with a simplified development lifecycle.

### Statement Evolution Context

The general strategy for query evolution is to replace the existing statement and its maintained tables with a new statement and new tables. The process is described in the [Confluent Cloud query evolution documentation](https://docs.confluent.io/cloud/current/flink/concepts/schema-statement-evolution.html#query-evolution) and follows two distinct patterns depending on whether the statement is stateless or stateful.

By design, any running Flink DAG is immutable, so the statement must be stopped and a new version started. This has direct implications for downstream consumers, especially non-idempotent ones.

A Flink SQL statement has only a few mutable elements:

* In Confluent Cloud, the principal name and compute pool assignment can be modified when stopping and resuming the statement.
* In-place schema modifications (such as with Materialized Tables)
* Selected table options via `ALTER TABLE SET (...)`

Developers can stop and resume statements using the Confluent Cloud Console, CLI, REST API, or Terraform.

Here is an example using the Confluent CLI:

```sh
# $1 is the statement name
confluent flink statement stop $1 --cloud $(CLOUD) --region $(REGION)

confluent flink statement resume $1 --cloud $(CLOUD) --region $(REGION)
```

When a SQL statement starts, it reads source tables from the beginning (or specified offsets), and the operators defined in the statement build their internal state.

Source operators use the latest schema version for key and value definitions at the time of deployment. References to configuration, user-defined functions (UDFs), and metadata are persisted with checkpoints.

Any subsequent modifications to these objects are not automatically propagated to running statements:

* A change to the schema of a source topic is not picked up by a running statement that references that topic.
* The same applies to other objects in the catalog, such as watermarks or UDFs.

One of the major drivers of Flink statement changes is upstream schema evolution: statements join multiple tables whose schemas may change over time. The following section reviews best practices for schema evolution in Flink pipelines.

### Schema compatibility

Flink works best when consuming topics configured with `FULL_TRANSITIVE` compatibility mode, which permits adding or removing fields as long as default values are defined. Newly added fields are ignored by running Flink statements until the statement is redeployed.

The following table lists schema compatibility types and their impacts on Flink:

| Compatibility type | Change allowed | Flink impact |
| --- | --- | --- |
| **BACKWARD** | Delete fields, add optional field | Does not allow replaying from earliest offsets |
| **BACKWARD_TRANSITIVE** | Delete fields, add optional fields with default values | Requires all statements reading from the impacted topic to be updated prior to the schema change |
| **FORWARD** | Add fields, delete optional fields | Does not allow replaying from earliest offsets |
| **FORWARD_TRANSITIVE** | Add fields, delete optional fields | Does not allow replaying from earliest offsets |
| **FULL** | Add optional fields, delete optional fields | Does not allow replaying from earliest offsets |
| **FULL_TRANSITIVE** | Add optional fields, delete optional fields | Reprocessing and bootstrapping are always possible: statements do not need to be updated prior to compatible schema changes. Compatibility and migration rules can be used for incompatible changes |
| **NONE** | All changes accepted | High risk. Does not allow replaying from earliest offsets |

With `FULL_TRANSITIVE` compatibility, older data can be read using the new schema, and newer data can be read using older schema versions ($X$, $X-1$, $X-2$). In a streaming pipeline, downstream Flink statements can read data produced with newer schemas and replay historical messages from older schemas, allowing producers and consumers to be upgraded independently.

Confluent Schema Registry supports Avro, JSON Schema, and Protobuf. Because Apache Avro was specifically designed with schema evolution in mind, it is the recommended serialization format for Flink pipelines.

* See the [schema refactoring demonstration](https://github.com/jbcodeforce/flink-studies/tree/master/code/flink-sql/07-schema-refactoring) in this repository.
* These compatibility best practices also apply to table definitions in Flink:
    * Define default values for optional fields in DDL:
        ```sql
        CREATE TABLE my_table (
            id BIGINT,
            raw_status STRING,
            -- Computed column acts as the column with a default value
            status AS COALESCE(raw_status, 'PENDING')
        );
        ```
    * In dbt models, the YAML schema defines column types while the `SELECT` query applies `COALESCE`:
        ```sql
        select
            id,
            coalesce(status, 'pending') as status,
            coalesce(updated_at, `$rowtime`) as updated_at
        from {{ ref('src_orders') }}
        ```

#### Schema evolution of a materialized table

To add a new column (such as `total_distance`) to a materialized table, use `CREATE OR ALTER MATERIALIZED TABLE` and specify the updated table definition and query:

```sql
CREATE OR ALTER MATERIALIZED TABLE dim_car_rides (
  driver_id STRING NOT NULL,
  total_rides BIGINT,
  total_distance DOUBLE,   -- added in this new version
  total_fare DOUBLE,
  car_type STRING,
  event_ts TIMESTAMP_LTZ(3),
  WATERMARK FOR event_ts AS event_ts - INTERVAL '5' MINUTE,
  PRIMARY KEY(driver_id) NOT ENFORCED
)
  START_MODE = RESUME_OR_FROM_BEGINNING
 AS   SELECT
    coalesce(driver_id, 'Dummy') as driver_id,
    count(*) as total_rides,
    sum(distance) as total_distance,
    sum(fare) as total_fare,
    coalesce(car_type, 'S') as car_type
  FROM `raw_rides` group by driver_id, car_type;
```

* By default, `START_MODE` is `RESUME_OR_FROM_BEGINNING`. If the query logic requires rebuilding state from historical data, use `FROM_BEGINNING` (see [supported start modes](https://docs.confluent.io/cloud/current/flink/reference/statements/create-or-alter-materialized-table.html#start-mode)).
* See the [Confluent documentation on pipeline evolution](https://docs.confluent.io/cloud/current/flink/how-to-guides/evolve-streaming-pipeline.html).

#### Handle multiple event types

The [Confluent documentation on multiple event types](https://docs.confluent.io/cloud/current/flink/how-to-guides/multiple-event-types.html) describes how to handle multiple record types in a single Kafka topic. Because this pattern increases the frequency of schema modifications and statement evolutions, consider the following rules:

* The topic uses an envelope schema referencing sub-schemas.
* When these schemas are registered in Schema Registry and use the default `TopicNameStrategy`, Flink automatically infers the table structure.
* Flink supports union types (for example, `eventDetail` can hold several record types while `contextInfo` remains uniform across all messages):
    ```json
    {
      "type": "record",
      "name": "AccountLifecycleEvent",
      "namespace": "io.confluent.flink.multievent",
      "fields": [
        {
          "name": "contextInfo",
          "type": {
            "type": "record",
            "name": "EventContext",
            "fields": [
              { "name": "eventName", "type": "string" },
              { "name": "correlationId", "type": "string" },
              { "name": "sourceSystem", "type": "string" }
            ]
          }
        },
        {
          "name": "eventDetail",
          "type": [
            "io.confluent.flink.multievent.DeviceSwapDetail",
            "io.confluent.flink.multievent.SubscriptionDetail",
            "io.confluent.flink.multievent.DeviceCloseDetail"
          ]
        }
      ]
    }
    ```
* The SQL query processes records by checking for non-null sub-records in the union:
    ```sql
    SELECT
        contextInfo.eventName,
        eventDetail.DeviceSwapDetail.*
    FROM account_events
    WHERE eventDetail.DeviceSwapDetail IS NOT NULL;
    ```
* For topics using `RecordNameStrategy` or `TopicRecordNameStrategy`, Flink initially infers a raw binary table.
* See the [multiple-event-types demonstration](https://github.com/jbcodeforce/flink-studies/tree/master/code/flink-sql/07-1-multiple-event-types) in this repository.

### 3.1- Stateless Flink Job Upgrade

#### Context

Use this procedure when deploying a new version of an existing stateless job. As described [above](#schema-evolution-of-a-materialized-table), the migration strategy depends on whether the sink is a standard streaming table or a materialized table, as well as its changelog mode.

#### Materialized Table Evolution

<figure markdown='span'>
![](./diagrams/stateless_MT_evolution.drawio.png)
<caption>Figure 3: Stateless Materialized Table Evolution Process</caption>
</figure>

1. The current (blue) Materialized Table is running, having processed historical source records into blue sink records.
1. Developers execute `ALTER MATERIALIZED TABLE` (or CI/CD deploys the new version). The query engine processes new (green) source records and outputs green records into the same topic.
1. With `RESUME_OR_FROM_BEGINNING`, Flink source operators continue reading from the saved offsets, avoiding duplicates.
1. Kafka consumers read both blue and green records, with green records reflecting the updated SQL logic.
1. Downstream Flink statements may be updated as well, cascading changes through to the pipeline endpoints.

#### Streaming Table Evolution

For ^^stateless streaming statement evolution^^, the figure below illustrates the process:

<figure markdown='span'>
![](./diagrams/stateless_evolution.drawio.png)
<caption>Figure 4: Stateless Streaming Table Evolution Process</caption>
</figure>

1. The new statement version is deployed with a CTAS pattern creating a `v2` table. It can process from a timestamp or offset:
    ```sql
    CREATE TABLE dim_orders_v2 (
        order_id BIGINT NOT NULL,
        product_id BIGINT,
        quantity BIGINT,
        price DOUBLE,
        cust_name STRING,
        cust_dob STRING,
        cust_cat STRING,
        PRIMARY KEY (order_id) NOT ENFORCED
    )
    DISTRIBUTED INTO 10 BUCKETS
    AS
    SELECT
        coalesce(o.order_id, -1) as order_id,
        o.product_id,
        o.quantity,
        o.price,
        c.name as cust_name,
        c.dob as cust_dob,               -- new
        c.category as cust_cat           -- new
    FROM orders as o /*+ OPTIONS('scan.startup.mode' = 'timestamp', 'scan.startup.timestamp-millis' = '1717763226336') */
    JOIN customers as c /*+ OPTIONS('scan.startup.mode' = 'timestamp', 'scan.startup.timestamp-millis' = '1717763226336') */
    ON o.customer_id = c.id;
    ```

    The new statement processes green and red records produced after the specified timestamp or partition offset.

1. Downstream consumers are stopped after processing blue and green records from `v1`. They are reconfigured to consume from `v2` starting from the offset or timestamp matching where `v1` stopped.
1. The original (blue) statement (`v1`) is stopped. Once all consumers read from `v2`, `v1` and its underlying topic can be decommissioned.

If downstream consumers are idempotent, they can replay records from `v2` without side effects even if some records are duplicated during the transition.

???+ info "Get statement offset and timestamp"
    Using the Confluent CLI:
    ```sh
    # Stop a running statement
    confluent flink statement stop dbt-streamhouse-src-customers-35926e --environment env-.... --cloud AWS --region us-west-2
    # Get information
    confluent flink statement describe dbt-streamhouse-src-customers-35926e --environment env-... --cloud AWS --region us-west-2
    ```

    Sample output:

    ```sh
    | Compute Pool             | lfcp-z |
    | Status                   | STOPPED  |
    | Status Detail            | This statement was stopped manually.
    | Latest Offsets           | cdc.public.customers=partition:5,offset:16;partition:4,offset:11;partition:3,offset:12;partition:2 |
    | Latest Offsets Timestamp | 2026-12-10 00:32:59 +0000 UTC
    ```

???+ info "Time window restart from a specific time"
    For windowed queries, it may be necessary to restart from the beginning of the time window in which the job terminated, filtering source records with `WHERE event_time >= window_start_timestamp` to align boundaries.


    From timestamp as long: ([tool to change date](https://www.epochconverter.com/) to bigint)
    ```sql
    # ...
    FROM usage_streams /*+ OPTIONS('scan.startup.mode' = 'timestamp',
    'scan.startup.timestamp-millis' = '<long-value>' */
    ```

???+ info "From partition/offset"
    The `status.latest_offsets` field in the statement description provides the last offset read per partition. Reading from specific offsets is primarily suitable for stateless statements where state does not need to be reconstructed.

    From offset
    ```sql
    # ...
    FROM usage_streams /*+ OPTIONS('scan.startup.mode' = 'specific-offsets',
    'scan.startup.specific-offsets' = 'partition:0,offset:42;partition:1,offset:300') */
    ```

#### Gotchas

* Incompatible changes to keyed state serialization often only show up at restore time; always test in staging with a copy of production state before running this recipe in production.
* Materialized tables do not preserve state across structural schema evolutions that require recreating the table.

### 3.2- Stateful Flink Job Upgrade

#### Context

Stateful Flink pipelines maintain operator state partitioned by primary key or accumulated over time windows.

<figure markdown='span'>
![](./diagrams/stateful_ctx.drawio.png)
<caption>Figure 5: Stateful Context</caption>
</figure>

* Flink statements running stateful operators (joins, aggregations, `GROUP BY`, time windows, CEP) maintain internal `<key, value>` state over changelog streams. The sink table can be a streaming table or a materialized table.
* Downstream consumers may be other Flink statements building their own state, or upsert sinks writing to Iceberg or JDBC tables.

#### Pre-requisites

* Allocate separate compute pools for each statement to ensure sufficient capacity during catch-up.
* Kafka topic retention must be long enough for Flink to reprocess the necessary historical window.
* Ensure source records and changelog history are preserved to rebuild state accurately.
* Sink tables should use compaction and upsert changelog mode where appropriate.

#### Procedure

For ^^stateful statements^^, it is necessary to bootstrap state from historical records, as illustrated below:

<figure markdown='span'>
![](./diagrams/stateful_evolution.drawio.png)
<caption>Figure 6: Stateful Statement Evolution</caption>
</figure>

The migration process consists of the following steps:

1. Create a DDL statement to define the new schema for `table_v2` (backed by a new Kafka topic `v2`).
1. Deploy the new statement with the `v2` name, starting from the earliest records (`scan.startup.mode = 'earliest-offset'`) to rebuild complete state from history.
1. As the new statement runs, it reconstructs its internal state and catches up to real-time (green) records. Wait until it catches up to the source topic head before migrating downstream consumers to `table_v2`.
1. Stop the original (v1) statement.
1. Halt downstream consumers. If downstream jobs are stateless or write to idempotent sinks, retain their current offsets. If downstream jobs are stateful, they must also be upgraded (e.g., by deploying a `v2` version that bootstraps from earliest).
1. Reconnect consumers to the new `v2` table. Downstream Flink statements must coordinate their upgrades to avoid duplicate or missing records.
1. Once all consumers have migrated to the new output topic, the original statement and output topic can be deprovisioned.

This process requires centralized coordination across pipeline deployments.

In open-source Flink, creating a savepoint or snapshot is the standard mechanism for stateful restarts. However, if the SQL/DML query logic or DAG structure has changed significantly, restoring state from a savepoint may be incompatible. In such cases, bootstrapping a new statement from earliest offsets is the recommended pattern.

When state size or catch-up volume is large, consider running the new statement in a separate compute pool to avoid starving the existing job.

???+ info "Materialized Table"
    When a stateful materialized table is altered with `START_MODE = 'FROM_BEGINNING'`, state is rebuilt from history. Because the underlying sink table and topic remain the same (no `v2` table is created), downstream consumers will observe duplicate records during reprocessing.

    ![](./diagrams/stateful_MT_evolution.drawio.png)

    1. `ALTER MATERIALIZED TABLE ... START_MODE = FROM_BEGINNING`
    1. The query engine rebuilds state and emits updated changelog records.
    1. Consumers must be idempotent to handle reprocessed duplicate records.

???- info "Rehydration pattern"
    The approach is to use UNION from the sink upsert table of the first statement to be updated, with the new streaming records:

    ![](./diagrams/rehydration.drawio.png)

    Use offset or timestamp based startup mode for the streaming input tables.

## 4- Scaling Jobs

### 4.1- Recipe: Scale a Flink Job to Handle Increased Load

#### Context

You observe sustained backpressure in the Flink UI or high operator utilization, and the job is falling behind (increasing end-to-end latency, growing Kafka lag, etc.).

In Confluent Cloud for Flink, you may see a "Compute Pool Exhausted" status on a statement or in compute pool metrics. CFUs also govern the maximum number of statements that can run within a pool. The autoscaler may attempt to scale above the pool's max CFU limit and report exhausted capacity.

#### Preconditions / Checklist

Check that:

* The upstream system can support higher parallelism (e.g., sufficient Kafka topic partition count).
* The Flink cluster has or can allocate enough resources (TaskManagers, CPU, memory).
* Telemetry is available for cluster CPU, memory, network, and disk I/O.

#### Inputs / Parameters

* Current job parallelism.
* Target parallelism.
* Environment details (e.g., Kubernetes deployment spec or managed configuration).

#### Procedure

1. Identify Bottleneck Operators: In the Flink UI, inspect:
    * Backpressure tab (which subtasks are under pressure).
    * Operator utilization and busy time.
    * State size and checkpoint duration.
    * The exact location of the bottleneck (source, transformation, sink).
    * Checkpoint frequency and state backend performance.

1. Verify External Constraints:
    * For Kafka sources:
        * Ensure partition count ≥ desired parallelism.
    * For sinks (databases, external systems) in Apache Flink or CP Flink:
        * Verify they can handle increased write concurrency.

1. Plan Parallelism Change: Because job state is keyed, changing parallelism usually requires restarting from a savepoint:
    * Trigger a savepoint.
    * Cancel the job (if required by your environment).
    * Redeploy the job with higher parallelism, restoring from that savepoint.

1. Adjust Cluster Resources:
    * If needed, scale out TaskManagers or underlying nodes/pods so that the job’s new parallelism can be scheduled.
    * Update resource requests/limits to avoid CPU starvation or frequent out-of-memory (OOM) errors.
1. Deploy and Monitor:
    * Start the job from the savepoint with increased parallelism.
    * Monitor:
        * Backpressure metrics.
        * Throughput and consumer lag.
        * Checkpoint duration and alignment times.

#### Validation

* Backpressure decreases or disappears on the previously saturated operators.
* End-to-end latency drops or stabilizes within target limits.
* No new bottlenecks appear elsewhere (e.g., at downstream sinks).

#### Rollback

If errors appear or performance degrades:

* Cancel the new deployment.
* Restore the previous parallelism from the pre-scale savepoint.
* Re-evaluate resource allocation or code hotspots before attempting to scale out again.


### 4.2- Recipe: Handling backpressure and hot keys

#### Context

Use this recipe when backpressure persists after you have checked cluster or compute-pool capacity, or when one parallel subtask is near 100% busy while sibling subtasks are mostly idle (high data skew). Kafka lag, Messages Behind, and CFU exhaustion can be symptoms of skew, not only of undersizing.

Contrast with [§4.1](#41-recipe-scale-a-flink-job-to-handle-increased-load): raising parallelism does not redistribute work when a single key owns most of the traffic. Tuning guidance also recommends resolving skew before scaling — see [Flink Tuning on Kubernetes](flink_app_tuning.md#when-to-scale-what).

#### Preconditions / Checklist

* Metrics available: Flink Web UI (OSS / CP Flink) or Query Profiler (Confluent Cloud).
* Keyed operators identified (`GROUP BY`, join keys, upsert / primary key, window key).
* Kafka partition (bucket) counts for source topics are known.
* Baseline recorded before changes: lag or Messages Behind, backpressure %, busy %, data skew %.

#### Inputs / Parameters

* Job or statement ID, current parallelism, and keyed columns.
* Observed skew and hottest subtask ID (from UI or Query Profiler).
* Chosen remediation: key enrichment, salting, two-phase aggregation, or repartitioning after keys are balanced.

#### Procedure

1. Confirm skew versus capacity:
    * High skew plus one hot subtask: continue here.
    * All subtasks hot and low skew: use [§4.1](#41-recipe-scale-a-flink-job-to-handle-increased-load).

1. Locate the hot operator:

=== "Apache Flink / CP Flink"

    In the Flink Web UI, open the Backpressure view and compare busy time and data skew across subtasks. Metric definitions are in [§9 Understanding the Flink UI](#9-understanding-the-flink-ui). Note which operator sits immediately upstream of the backpressured edge.

=== "Confluent Cloud"

    Open the statement Query Profiler and inspect backpressure, busyness, and skew at task and operator level. See [Query Profiler](../techno/ccloud-flink.md#query-profiler). Correlate with Messages Behind / pending records on the statement.

1. Identify the hot key(s):

    Count records by candidate key over a recent window (full-history counts can mislead during catch-up):

    ```sql
    SELECT
        id,
        tenant_id,
        count(*) AS record_count
    FROM table_name
    GROUP BY id, tenant_id
    ```

    Order by `record_count` descending and look for keys that dominate. For percentile / z-score classification, see [How to search for hot key?](../coding/flink-sql-2.md#troubleshooting-sql-statement-running-slow).

1. Pick a remediation (ordered ladder):

    Apply the lightest change that the business model allows:

    1. Enrich the key or add a dimension when a second column is available and correct for the aggregation or join (composite `GROUP BY`, or `DISTRIBUTED BY HASH(k1, k2)` on sink tables). See [partition and distribution notes](../coding/flink-sql-1.md).
    1. Salt hot keys for joins or aggregations: attach a salt, process locally, then merge on the original key. Example pattern (join on salted keys):

        ```sql
        -- Local path: join / aggregate on (business_key, salt_id)
        -- Global path: re-aggregate or upsert by business_key only
        SELECT u.*, g.group_name
        FROM users_salted u
        JOIN groups_salted g
          ON u.group_id = g.id AND u.salt_id = g.salt_id;
        ```

        Lab scripts: [code/flink-sql/04-2-joins/data_skew](https://github.com/jbcodeforce/flink-studies/tree/master/code/flink-sql/04-2-joins/data_skew).

    1. Pre-aggregate or split hot-key traffic onto a dedicated statement or topic so the main keyed operator stays balanced.
    1. Only after keys are evenly distributed, increase partitions and parallelism using [§4.1](#41-recipe-scale-a-flink-job-to-handle-increased-load).

1. Deploy and verify:

    * Logic or key changes on stateful statements follow statement evolution / savepoint practices in [§3 Upgrading Jobs Safely](#3-upgrading-jobs-safely).
    * After deployment, watch skew %, backpressure, and lag for 10–15 minutes at steady state (not only during catch-up).

#### Validation

* Data skew drops on the previously hot operator.
* Backpressure falls across subtasks, not only as a job-level average.
* For salted paths: final merge restores correct global aggregates / upserts (no duplicates, no missing keys).

#### Rollback

* Revert to the previous statement or job version. On OSS / CP Flink with state, restore from the pre-change savepoint if the DAG is still compatible.
* If salting produced wrong results, stop the new statement, keep consumers on the prior sink, and discard or quarantine the salted output topic.

#### Gotchas

* Scaling past Kafka partition count does not raise source throughput; scaling a keyed operator does not help when one key owns the load.
* Salting without a final merge breaks global aggregations and upsert semantics. Prefer matching upsert/primary keys and bucket keys where possible ([flink-sql-2](../coding/flink-sql-2.md#understand-the-physical-execution-plan-for-a-sql-query)).
* Null and default keys (`NULL`, `''`, `0`, `'unknown'`) are classic hot keys; fix upstream or route them explicitly.
* Temporary skew during catch-up or backfill can look like a permanent hot key — wait for steady state before changing keys.
* Broader bottleneck triage (network, RocksDB, GC) remains in [§7.2](#72-identifying-bottlenecks-sources-network-rocksdb).

## 5- Backfills and Reprocessing
### 5.1- Recipe: Replaying Kafka topics from older offsets
#### Context

You need to recompute results for a historical period (for example, due to a bug or schema issue), typically from Kafka-based sources. Always assess whether state must be rebuilt from earliest records or from a specific offset/timestamp, and ensure Kafka topic retention covers the entire backfill window.

#### Preconditions / Checklist
* Kafka (or equivalent source) retains data for the desired backfill window.
* Downstream systems can accept re-ingestion, or you have a separate backfill sink/topic.
* Determine whether the backfill job should run alongside the production job or if the production job should be paused during backfill.
* Access to the `confluent` CLI for Confluent Cloud.

#### Inputs / Parameters
* Source topics and partitions.
* Time/offset range for backfill.

=== "Confluent Cloud"
    Use the Confluent CLI or Flink statement REST API to retrieve latest offsets and timestamp information:

    ```sh
    confluent flink statement describe <statement_name>
    ```

* Desired output location (same sinks or separate backfill tables/topics).
* Expected data volume and runtime.

#### Procedure

1. Choose Backfill Strategy:
    * Separate backfill job: Same codebase with a distinct statement/job name, reading from earlier offsets and writing to dedicated backfill sinks.
    * Repoint prod job: Temporarily rewind offsets and write into the primary sinks (riskier; requires idempotent sinks or downstream deduplication).

1. Configure Source Start Position:
    * For Kafka, configure a start offset or timestamp (e.g., “start from timestamp T0”):
        ```sql
        ...
            FROM transactions
            /*+ OPTIONS(
                'scan.startup.mode' = 'specific-offsets',
                'scan.startup.specific-offsets'  = 'partition:0,offset:10;partition:1,offset:123'
            ) */;
        ```

    * Ensure the backfill job will not auto-reset to latest if it encounters errors.

1. Isolate or Protect Downstream:
    * Use dedicated output topics/tables for backfill where possible.
    * If writing to production sinks, ensure idempotency or deduplication and coordinate with downstream consumers.
1. Deploy Backfill Job:
    * Use a job configuration tuned for throughput (higher parallelism, possibly relaxed latency constraints).
    * Ensure checkpointing is enabled (for large backfills) to allow recovery if interrupted.
1. Monitor Runtime:
    * Monitor progress via Kafka consumer lag and job metrics.
    * Ensure the backfill job does not starve production resources.
1. Finalize:
    * When backfill completes: Swap backfill data into production tables (if using separate sinks) or resume normal processing.
    * Stop and undeploy the backfill job.
#### Validation

* Verify target sinks: Row counts, key distributions, and sample records match expectations.
* Confirm that no prolonged performance impact occurred on production clusters.
#### Rollback / Contingency
* If the backfill misbehaves (e.g., incorrect logic), stop the job and discard backfill outputs if isolated.
* For shared sinks, execute a corrective cleanup step (e.g., delete or overwrite the affected time window).

## 6- Monitoring & Alerting

### Context

To monitor Apache Flink production jobs effectively, establish an observability pipeline using external tools such as Prometheus, Grafana, Datadog, or Splunk. While the built-in Flink Web UI is excellent for real-time triage, it does not provide the historical data tracking or advanced alerting infrastructure needed to catch performance regressions or state degradation.

[Confluent Cloud Flink metrics](https://docs.confluent.io/cloud/current/flink/operate-and-deploy/monitor-statements.html) can be exported to [third-party tools](https://docs.confluent.io/cloud/current/monitoring/third-party-integration.html) such as Prometheus and Grafana ([see also the Metrics REST API](https://api.telemetry.confluent.cloud/docs/descriptors/datasets/cloud)).

The [confluent-cloud-flink-workshop/flink-monitoring](https://github.com/confluentinc/confluent-cloud-flink-workshop/tree/master/flink-monitoring) repository includes a Grafana dashboard for Confluent Cloud for Apache Flink and a local Grafana + Prometheus setup runnable via Docker ([see deployment in this repository](https://github.com/jbcodeforce/flink-studies/tree/master/deployment/cc-flink-monitoring)).

#### Preconditions / Checklist

=== "Confluent"
    * Deploy statements into one or more compute pools.
    * Obtain a service account and API key/secret with permissions to access metrics.
    * Configure Prometheus with your Confluent Cloud API key/secret and Flink resource IDs, or copy the configuration from the Confluent Cloud Metrics integration UI.

=== "Apache Flink"
    * Deploy a Flink application.
    * Access the Flink Web UI.

### 6.1- Key metrics to watch (checkpointing, backpressure, task failures, JVM)

#### What to monitor in a custom Flink dashboard

In general, monitor the following core dimensions:

* **Throughput / backlog:** `num_records_in`, `num_records_out`, `num_records_in_from_topics`, `pending_records`
* **Latency / timeliness:** `current_input_watermark_milliseconds`, `current_output_watermark_milliseconds`, `max_input_lateness_milliseconds`
* **Failures / health:** `io.confluent.flink/statement_status`
* **TaskManager saturation:** Assess CPU usage %; scale when utilization exceeds 80%.

=== "Apache Flink"
    * **Checkpoint health** is the most reliable proxy for the overall stability and throughput capacity of a stateful Flink application:
        * **lastCheckpointDuration:** Track spikes in checkpoint duration. If duration approaches the checkpoint interval, checkpoints will queue up and stall the pipeline.
        * **lastCheckpointSize:** Alert on continuous, uncontrolled growth over time. This typically indicates a state leak, an unbounded window, or a missing state TTL configuration.
        * **numberOfFailedCheckpoints:** This value should remain at zero. Investigate failures immediately, as missing checkpoints risk data loss in the event of hardware failures.
        * **lastCheckpointAlignmentTime:** Monitor this to identify uneven partition throughput. High alignment times indicate upstream operators are sending data at unbalanced speeds.

=== "Confluent Cloud"
    * Checkpoint internals are fully managed and not exposed directly to end users.
    * **Throughput / backlog:** `io.confluent.flink/num_records_in`, `io.confluent.flink/num_records_out`, `io.confluent.flink/num_records_in_from_topics`, `io.confluent.flink/pending_records`.
    * **Compute pool saturation:** Compare current CFUs against the CFU limit for the pool (recommended alert threshold).

    The following metrics are essential to monitor:

    | Field | Why to consider |
    | --- | --- |
    | **Status** | Verifies the operational state of the Flink query |
    | **Statement CFU** | Server resources used by the statement. **One CFU can typically process 1,000+ records per second (RPS)** |
    | **Messages Behind** | Indicates if the query is falling behind or under backpressure. "Messages Behind" and "Pending Records" represent the same metric: total unconsumed records across source partitions |
    | **num_records_in** | Total number of records this statement has received |
    | **num_records_out** | Rate and count of messages produced by the query |
    | **State Size (GB)** | Total managed state volume (keep low; alert when exceeding thresholds such as 300+ GB) |
    | **current_input_watermark_ms** | The latest watermark timestamp received (in milliseconds) for the given table |
    | **current_output_watermark_ms** | The latest watermark timestamp produced (in milliseconds) for the given table |
    | **cfu_minutes_consumed** | Cumulative CFU minutes consumed since the last measurement |
    | **backpressure_time_ms_per_second** | Milliseconds this task spent backpressured per second |
    | **busy_time_ms_per_second** | Milliseconds this task spent actively processing per second |

    Monitor statement status (`FAILED`, `PENDING`, `DEGRADED`). Some failures are recoverable automatically, while others require intervention:

    | | Recoverable | Non-recoverable |
    | --- | --- | --- |
    | **User** | Kafka topic deletion, loss of access to cloud resources | Deserialization/serialization exception, arithmetic exception, unhandled user code exception |
    | **System** | Checkpointing failure, transient networking disruption | Persistent hardware or cluster infrastructure failure |
    | **Actions** | If recovery fails repeatedly and the error is a user exception, inspect the statement's `status.detail` message. For persistent infrastructure errors, contact Confluent Support | User must fix the query or bad data |

    Enable cloud notifications and monitor consumer lag metrics. As a general best practice, alert on `current_cfus` approaching `cfu_limit` to prevent compute pool exhaustion.

    The `io.confluent.flink/pending_records` metric is critical: it corresponds to Kafka consumer lag and "Messages Behind" in the Confluent Cloud UI. Alert on sustained or growing lag.

    At the statement level, metrics can be tracked over time:

    ![](../techno/images/statement_metrics.png)

    The maximum CFU capacity configured on a compute pool acts as a boundary for all statements running within it. While individual statements cannot have explicit resource limits set manually, statement scaling is managed and bounded by the control plane.

### 6.2 Baseline dashboards and alerts

#### Inputs / Parameters

#### Procedure

1. [Configure a metric integration](https://confluent.cloud/settings/metrics/integrations?integration=prometheus) for your monitoring platform.
1. For Metrics REST API access, construct a bearer token using the Key ID as the username and Key Secret as the password.
1. [Locally] Start Docker Compose ([see the example in the deployment folder](https://github.com/jbcodeforce/flink-studies/tree/master/deployment/cc-flink-monitoring)).

#### Gotchas

* Metric values over different time windows may reflect different roll-up bucket resolutions: for example, viewing "Last 24 hours" vs. "Last 6 hours" may show slightly different peak rates due to metric binning/downsampling. Shorter time windows provide finer granularity.

## 7- Performance Testing

### 7.1 Establish a Performance Testing Platform
#### Context
Load testing Apache Flink applications requires a shift from traditional request-response testing to a stream-centric approach. Instead of testing concurrent users, you are testing **sustained throughput, event-time latency, and state stability** under pressure.

As with any performance test, clearly define what you are optimizing for. Choose a primary goal per test run, such as:

* Throughput (RPS / MBps) per Flink application and per Kafka topic
* End‑to‑end latency: from source event time to sink emission
* Resource efficiency: CPU utilization, state size, disk I/O, network I/O

In a classic shift-left real-time processing architecture where Kafka topics and Flink jobs build bronze, silver, and gold records, timestamps can be measured at multiple stages:

<figure markdown="span">
![](./images/perf_test_basic.drawio.png)
</figure>

This diagram supports discussions regarding latency definitions and measurement points:

* **Throughput Testing:**
    * As a rule of thumb, benchmarks show that Flink can process ~10,000 records per second per CPU core. Throughput may decrease with larger record payloads, complex state, key skew, or high cardinality.
    * Measure maximum processing rate (events/second).
    * Evaluate parallel processing capabilities.

* **Latency Testing:**
    * Measure end-to-end processing latency from source event time to sink.

* **Scalability Testing:**
    * Test horizontal scaling by assessing CFU increases up to limits, and evaluate when statements should be split.
    * Evaluate JobManager performance under load.
    * Test with increasing data volumes.
    * Monitor resource utilization.

**Key metrics to track:**

* Timestamp when the Flink job is submitted
* Timestamps when Flink SQL statement deployment starts and finishes
* Time taken to clear accumulated backlog/lag
* Messages processed per second per Flink statement
* End-to-end event-time latency from source ingestion to sink emission

The following diagrams illustrate test architectures for each target platform:

=== "Confluent Cloud"
    For Confluent Cloud, network placement of producers and consumers is a factor in latency measurements.

    ![](./diagrams/cc-perf-test.drawio.png)

=== "Apache Flink / Confluent Platform Java App"
    ![](./diagrams/flink-java-perf-test.drawio.png)

=== "Confluent Platform / Flink OSS - SQL"
    ![](./diagrams/k8s-flink-sql-perf-test.drawio.png)

#### Sizing Baselines & Heuristics

* Typical Flink node configuration:
    * 4 CPU cores with 16 GB memory
    * Target throughput: 20–50 MB/s of data
    * Jobs with significant state benefit from additional memory
* Scaling strategy: Scale vertically before scaling horizontally.
* Latency impact on resources: Tighter latency requirements increase resource demands:
    * Sub-500ms latency: +50% CPU, frequent checkpoints (10s), boosted parallelism
    * Sub-1s latency: +20% CPU, extra buffering memory, 30s checkpoints
    * Sub-5s latency: +10% CPU, moderate buffering, 60s checkpoints
    * Relaxed latency (>5s): Standard resource allocation

[See the Flink Estimator tool](https://github.com/jbcodeforce/flink-estimator)

#### Preconditions / Checklist

You need access to:

* **Kafka cluster:** 1–3 topics with sufficient partitions (e.g., 42 partitions across at least 3 broker nodes).
* **Data generator:** Producer applications capable of generating 1–7 KB messages at rates of 40k–500k records/sec. The goal is high key cardinality to exercise state backends (e.g., up to hundreds of gigabytes of state). When testing join operators, schemas must include corresponding foreign keys. A sample test schema:
    ```json
    timestamp: long - unix timestamp
    record_id: long - incrementing record number
    user_id: long - for something to key by
    cat_id: long - for something else to key by
    group_id: long - for more to key by
    payload: string - to make a record big or large.
    ```

    You can use `kafka-producer-perf-test.sh` (located in the `bin/` directory of your Kafka installation) to simulate load on a Kafka topic ([see Confluent Kafka producer hands-on guide](https://developer.confluent.io/courses/architecture/producer-hands-on)).

* **Benchmark Flink jobs:** Use canonical queries that reflect target production workloads:
    * Stateless 1:1 transform: Baseline maximum throughput; Kafka I/O or partitions are typically the limiting factor, not Flink.
    * CPU-intensive stateless transform (e.g., JSON parsing, heavy regex, or scalar UDFs): Typically CPU-bound.
    * Joins and aggregations with realistic key cardinality and state size: State backend access patterns dominate throughput.
    * Remote UDF workload: Measures RPC and network serialization overhead.

* Telemetry, metrics export, and Grafana dashboards configured.

#### Procedure

1. Create Kafka topics for testing.
1. Calibrate the data generator.
1. Launch the benchmarking job.
    * Example SQL query for stateful window processing:
        ```sql
         INSERT INTO SinkTable
                SELECT
                    `user_id`,
                    COUNT(*) AS `event_count`,
                    ROW(
                        LAST_VALUE(`timestamp`),
                        LAST_VALUE(`record_id`),
                        LAST_VALUE(`cat_id`),
                        LAST_VALUE(`group_id`),
                        LAST_VALUE(CAST(`payload` AS VARCHAR))
                    ) AS `last_record`
                FROM TABLE(
                    TUMBLE(TABLE SourceTable, DESCRIPTOR(proc_time), INTERVAL '5' MINUTE)
                )
                GROUP BY `user_id`, `window_start`, `window_end`;
        ```

1. Monitor job metrics via the Flink Console / Web UI.
1. Inspect system metrics in Grafana.
1. Validate worker node disk and network I/O throughput.

#### Gotchas

* [See Apache Flink performance tuning documentation](https://nightlies.apache.org/flink/flink-docs-stable/docs/dev/table/tuning/).
* [See the end-to-end performance testing demo in this repo](https://github.com/jbcodeforce/flink-studies/tree/master/e2e-demos/perf-testing).

### 7.2- Identifying bottlenecks (sources, network, RocksDB)
#### Context

Use this recipe when throughput or latency SLOs are missed and the root cause is unclear. Symptoms include sustained backpressure, growing checkpoint duration, or single subtasks at 100% utilization while others are idle.

The full symptom-to-diagnosis playbook with observability stack guidance is in [Flink Tuning on Kubernetes §9](flink_app_tuning.md#9-identifying-bottlenecks-backpressure-gc-pressure-checkpoint-lag).

#### Preconditions / Checklist

* Flink Web UI or Prometheus metrics available.
* Baseline checkpoint history and consumer lag recorded.

#### Procedure

1. Open Flink UI → Backpressure tab; note red operators and subtask skew.
2. Check Checkpoints → History for duration vs interval.
3. Use the bottleneck table in [flink_app_tuning.md §9](flink_app_tuning.md#9-identifying-bottlenecks-backpressure-gc-pressure-checkpoint-lag) to map symptoms to first tuning knob.
4. Apply one change; re-measure before proceeding.

#### Rollback

Revert the last configuration change; redeploy from savepoint if stateful.

#### Gotchas

* Scaling parallelism before fixing hot keys wastes resources.
* See [Architecture cookbook](../architecture/cookbook.md) for metric definitions.

### 7.3- GC/memory tuning, network/shuffle tuning
#### Context

Use when TaskManagers show GC pauses, OOMKilled events, or shuffle-related backpressure with low CPU. These issues often trace to misaligned Flink process memory, managed memory, or network buffer settings on Kubernetes.

Detailed recipes and configuration keys are in [Flink Tuning on Kubernetes §3, §7, and §8](flink_app_tuning.md#3-memory-model-heap-managed-network-and-metaspace).

#### Preconditions / Checklist

* JVM GC metrics or logs available (`Status.JVM.GarbageCollector.*`).
* Pod memory limits and `taskmanager.memory.process.size` documented.

#### Procedure

1. For GC pressure: rebalance heap vs managed memory (§3); align pod limits with process size (§2).
2. For direct buffer OOM or shuffle backpressure: tune `taskmanager.network.memory.*` (§7).
3. For RocksDB disk thrashing: increase managed memory and block cache (§3, §6).

#### Rollback

Revert memory and network settings; redeploy from savepoint if required.

#### Gotchas

* Network memory increases reduce heap or managed memory unless total process size grows.
* See [Cluster management §1.0](cluster_mgt.md#10-sizing-flink-resources) for the TaskManager memory diagram.

## 8- Common Incident Recipes

See the Confluent documentation on [troubleshooting Flink SQL statements](https://docs.confluent.io/cloud/current/flink/operate-and-deploy/query-profiler.html#troubleshoot-flink-sql-statements) and the how-to guide on [resolving common query problems](https://docs.confluent.io/cloud/current/flink/how-to-guides/resolve-common-query-problems.html).

### 8.1 Job stuck in “restarting” or “failing” loop
#### Context

A job repeatedly fails and auto-restarts due to its restart strategy, causing instability and potentially thrashing external systems.

#### Preconditions / Checklist
* You can modify job configuration or redeploy.
* You have access to logs and metrics.
#### Inputs / Parameters

* JOB_ID.
* Recent error stack traces.
* Restart strategy configuration.

#### Procedure

1. Pause or Limit Impact if Needed:
    * If the job is causing harm (e.g., hammering a database or producing corrupt data), consider:
        * Lowering restart frequency temporarily (updating restart strategy), or
        * Cancelling the job until you identify the root cause.
1. Identify Root Cause Error:
    * From the Flink UI or logs, capture the exception causing the failure:
        * Is it data-related (poison pill record)?
        * External system error (timeout, HTTP 429/500 responses)?
        * Program bug (NPE, arithmetic error, etc.)?
1. Classify Incident:
    * Data/record issue: Single poison pill message or schema mismatch.
    * Infrastructure issue: External system downstream or slow.
    * Code bug: Deterministic exception on specific inputs.
1. Choose Temporary Mitigation:
    * Data/record issue: Implement dead-letter queue mechanism or filtering; redeploy job.
    * Infrastructure issue: Throttle load, increase timeouts, or temporarily pause the sink.
    * Code bug: Hotfix code in staging → redeploy from last savepoint.
1. Redeploy from Last Known Good State:
    * Use the most recent successful checkpoint or savepoint before the incident.
    * Ensure that the new version handles the problematic condition.

#### Validation
* Job stays in RUNNING state over your defined stability window.
* Alerts for repeated failures clear.
#### Rollback

If the hotfix fails, roll back to the last known good version with a mitigation that avoids the triggering condition (e.g., filtering the offending key).

### 8.2- Recipe: Handling Persistent Checkpoint Failures
#### Context

You are seeing alerts that a job’s checkpoints are failing for several consecutive attempts, or the Flink UI shows repeated checkpoint failures. Prolonged failure threatens your ability to recover reliably and meet recovery SLOs.

#### Preconditions / Checklist
Access to:
* Flink Web UI.
* Logs for JobManager and TaskManagers.
* State backend storage system (e.g., S3/GCS/HDFS).
* Know the job’s criticality and tolerated downtime (can you pause input or not?).

#### Inputs / Parameters

* Job name / JOB_ID.
* Time window of failures.
* Checkpoint directory URI (from job configuration).
#### Procedure

1. Inspect Failure Reason in Flink UI: In the job’s Checkpoints tab, open a failed checkpoint and review the error message:
    * Storage-related (e.g., permission denied, quota exceeded).
    * Timeout / slow I/O.
    * Operator-specific errors during snapshot.
    * Serialization errors.
1. Check Storage Health: If errors mention the state backend or filesystem:
    * Attempt a small write/read manually to the checkpoint directory from a node or pod with similar permissions.
    * Verify IAM/ACLs, quotas, and recent infrastructure changes.
1. Check Operator Logs:
    * Look for stack traces near checkpoint failure times.
    * If a specific operator fails during snapshotting, note which one (e.g., custom sink, third-party connector).

1. Validate Checkpoint Configuration:
    * Compare checkpoint interval against average checkpoint duration.
    * Review state size growth trends.
1. Immediate Stabilization Options: Depending on what you found:
    * Storage issue: Fix permissions/quotas; once resolved, checkpointing should resume without restarting the job.
    * Timeout or high I/O latency:
        * Temporarily increase checkpoint timeout.
        * Increase checkpoint interval to reduce pressure.
    * Operator-specific bug:
        * Decide whether to temporarily disable that operator, hotfix its code, or deploy a version that bypasses the failing path.
1. Stabilize Failing Jobs: If the job remains unstable, take a manual savepoint (if possible) or pause upstream ingest, then restart from the last successful checkpoint/savepoint.

#### Validation

* Verify that new checkpoints complete successfully over several consecutive attempts.
* Monitor checkpoint duration and size for stability.

#### Rollback / Contingency

If your configuration changes worsen performance:

* Revert checkpoint interval/timeout to previous values.
* If no quick fix is available, escalate: consider pausing job input or taking the job offline with communication to downstream consumers.

#### Gotchas

* Changes in upstream schema or data volume spikes can indirectly cause checkpoint issues (e.g., larger state, slower snapshots).
* If using a shared object store, another concurrent workload may have altered storage performance characteristics.

### 8.3 State corruption or version mismatch
#### Context

When restoring a job from a checkpoint or savepoint fails due to incompatible state serializer changes, modified state data types, structural DAG alterations without state migration, or corrupted state backend files.

#### Preconditions / Checklist

* Access to JobManager and TaskManager logs.
* URI and permissions to inspect savepoint and checkpoint storage.
* Copy of the previous working application version / query definition.

#### Inputs / Parameters

* Error stack trace from JobManager (e.g., `StateMigrationException`, `IncompatibleSerializerException`, or `IOException`).
* Target savepoint / checkpoint path.

#### Procedure

1. **Diagnose the failure type:**
    * Incompatible schema / serializer: Occurs when a Java/Scala state POJO changed fields incompatibly or SQL operator state layout changed across major query rewrites.
    * Corrupted storage metadata: Missing `_metadata` file or missing segment files on object storage.
1. **Determine recovery path:**
    * If the DAG or data model changed incompatibly: Re-deploy the query as a new version starting from earliest offsets (`scan.startup.mode = 'earliest-offset'`) to bootstrap clean state from source changelogs.
    * If using open-source Flink with DataStream: Use the [State Processor API](https://nightlies.apache.org/flink/flink-docs-stable/docs/libs/state_processor_api/) to read, transform, and write a compatible savepoint.
    * If storage is transiently unavailable: Verify object store credentials and retry restoration from the last valid checkpoint.

#### Rollback

Revert to the previous application JAR or Flink SQL statement version and restore from the last verified compatible savepoint.

#### Gotchas

* Always test stateful upgrades and savepoint restoration in a staging environment using a production state snapshot before deploying to production.

### 8.4 Flink SQL debugging

#### Context

With higher levels of abstraction, diagnosing SQL statement execution differs from debugging Java-based DataStream applications. This section reviews tools and practices for troubleshooting Flink SQL statements in Confluent Cloud and self-managed environments.

##### Statement Lifecycle

| State | Meaning | Action |
| --- | --- | --- |
| **PENDING** | Waiting for CFUs | Check compute pool utilization |
| **RUNNING** | Actively processing | Monitor lag, watermarks, state size, throughput |
| **COMPLETED** | Finished (DDL/bounded) | Normal for one-time operations |
| **FAILED** | Unrecoverable error | Check logs, fix root cause |
| **DEGRADED** | Checkpointing failing | Investigate state growth or resources |
| **STOPPED** | Manually stopped | Resume or delete |

#### Preconditions / Checklist

* For Confluent Cloud: Access to the Cloud Console and Flink Workspace permissions.

#### Inputs

The following tools and views help diagnose Flink SQL statement issues:

* **Statements list view:** Displays status across statements. Key columns include:
    * Status: Current state
    * Messages Behind: Consumer lag (0 = healthy, growing = problem)
    * Messages In/Out: Throughput + source/sink watermarks
    * CFU: Resource consumption
    * Time Created: How long it has been running

    ![](./images/statement_list.png)

* **Statement Detail view:** Provides real-time and historical metric charts for a selected statement:
    ![](./images/statm-detail-view.png)

    * Assess watermark progression
    * Review CFU consumption over time. High CFU usage paired with low throughput typically indicates query inefficiency or data skew.

* **Query Profiler:** Visual representation of the physical execution DAG showing operator-level metrics (backpressure, busyness, skew).
* **Run `EXPLAIN`:** Inspect the physical execution plan to identify state-intensive operators without state TTL (e.g., unbounded stream joins):
    ```
    [8] StreamJoin
    Changelog mode: append
    State size: high
    State TTL: never
    ```

* Metrics API
* Snapshot queries for state inspection

## 9- Understanding the Flink UI

#### Context
The Flink Web UI is essential for debugging and inspecting misbehaving jobs.

The Flink Web UI is described in detail in [David Anderson's article on the Flink Web UI](https://developer.confluent.io/courses/apache-flink/web-ui-exercise/), the official Apache Flink Web UI documentation, and the guide on [understanding execution plans with EXPLAIN](https://nightlies.apache.org/flink/flink-docs-stable/docs/dev/table/sql/explain/).

#### Preconditions / Checklist
In open-source Flink, the Web UI is available once the cluster is running (default local URL: [http://localhost:8081](http://localhost:8081)).
#### Procedure
The Web UI provides the following key views and metrics:

* **TaskManagers view:** Displays active TaskManagers (worker nodes) and available Task Slots.
* **Jobs view:** Shows running and completed jobs. The interactive job graph displays the tasks executing operators in the DAG, matching the `EXPLAIN` execution plan.
* **Task metrics:** Key indicators include **backpressure, busyness, and data skew**:
    * **Backpressure:** The percentage of time a subtask was blocked from emitting records because downstream subtasks were saturated. `Backpressured max` indicates the maximum backpressure across all parallel subtasks over the sample window.
    * **Busyness:** The percentage of time subtasks spent actively processing records during the window.
    * **Data Skew:** Measures variance in throughput across parallel subtasks (100% indicates severe skew where a single subtask handles all traffic).
* **Checkpoints:** View checkpoint history, alignment duration, and state size trends.
* **Backpressure tracker:** Identify bottleneck operators in the DAG.
* **Watermarks:** Track event-time progression per partition and operator.
* **Logs and thread dumps:** Access JobManager and TaskManager logs directly.

Network metrics (Bytes Received / Records Received) measure internal network shuffle between TaskManagers, not external source/sink I/O.

In Confluent Cloud, the Query Profiler provides equivalent observability directly within the Statement detail view:
![](./images/query-profiler.png)
