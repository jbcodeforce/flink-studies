# Flink SQL Advanced Topics


## PROCTIME

Processing Time (proctime) in Apache Flink refers to the system time of the local machine (TaskManager node) executing a specific transformation operator. It looks simpler as it does not require watermark, timestamp extraction and out-of order event handling. It operates directly at the physical execution layer of a Flink TaskManager.

TaskManager calls `System.currentTimeMillis()` at the precise instant an operator thread processes an incoming record.

For accuracy, replayability with same results requirements, Confluent Cloud does not support proctime. It is non-deterministic, because proctime relies on wall-clock time, re-processing streaming data during job recovery (from savepoints or checkpoints) evaluates against the new system time, completely altering window assignments and aggregations.

One of the classical impact is when reprocessing historical data through a 5-minute tumbling window will group all replayed records into the single 5-minute window corresponding to the recovery execution window, collapsing the historical distribution.

When downstream operators introduce backpressure, records stall inside intermediate network buffers.The arrival time at the operator execution thread is artificially delayed. Records produced at T_0 might be stamped with proctime T_0 + Delta t, causing window skew and inaccurate throughput measurements. Long Java garbage collection pauses produce identical anomalies: records buffered during a GC pause are processed immediately afterward in a dense batch, incorrectly filling downstream processing-time windows.

Clock synchronization between nodes running the task manager needs to be in place, using Network Time Protocol.

In SQL, Apache OSS the following DDL uses the function

```sql
CREATE TABLE user_clicks (
    user_id STRING,
    url STRING,
    click_time AS PROCTIME() -- Declares a processing-time attribute
) WITH (
    'connector' = 'kafka',
    'topic' = 'user-clicks',
    'properties.bootstrap.servers' = 'localhost:9092',
    'format' = 'json'
);
```

Then a tumblink window will use this time:

```sql
SELECT 
    user_id,
    COUNT(*) AS click_count,
    TUMBLE_START(click_time, INTERVAL '1' MINUTE) AS window_start,
    TUMBLE_END(click_time, INTERVAL '1' MINUTE) AS window_end
FROM user_clicks
GROUP BY 
    user_id, 
    TUMBLE(click_time, INTERVAL '1' MINUTE);
```

## Changelog PTFs

A changelog is a stream of row-level changes, where each record says whether a row was created, updated, or deleted. Some sources use their own format to carry the change operation. Confluent Cloud for Flink has now two PTF to control how to interpret and then produce changelog streams. 

See the [Confluent Cloud documentation](https://docs.confluent.io/cloud/current/flink/reference/functions/changelog-conversion.html) and the [How-to guide](https://docs.confluent.io/cloud/current/flink/how-to-guides/read-write-custom-changelog.html). The how to guide is also implemented as a demonstration in [code/flink-sql/16-changelog-conversion](https://github.com/jbcodeforce/flink-studies/tree/master/code/flink-sql/16-changelog-conversion). It reads `raw_orders` records (append-only, carry a user-defined 'op' STRING field) and uses the FROM_CHANGELOG Process Table Function (PTF) to translate each custom op code into the matching Flink internal row kind:


| PTF | Direction | What it does |
|---|---|---|
| `FROM_CHANGELOG` | **Inbound** | Reads an append-only stream carrying a user-defined op field and converts it into a Flink updating table by mapping each op code to a Flink row kind (`+I`, `-U`, `+U`, `-D`). |
| `TO_CHANGELOG` | **Outbound** | Converts a Flink updating table back into a plain append stream where every row (including deletes) carries an explicit op code a non-Flink consumer can act on. |
| `TO_APPEND` | **OutBound** | Convert an upsert or retract table into an append: `SELECT * FROM TO_APPEND(input => TABLE customers)`. Convert a table to a stream for event-time processing. It drops the delete.|

A demonstration pipeline:

![](./diagrams/d16_flow.drawio.png)


## Lightning Tables

[Lightning Table](https://docs.confluent.io/cloud/current/lightning-tables/overview.html) is a low-latency query engine tightly integrated with the Confluent Streamhouse, designed to power real-time analytics and AI-driven applications. It is a scalable, distributed architecture to support thousand of concurrent queries. Clients can access via HTTP, MCP, CLI or JDBC.


* [Lightning Queries](https://docs.confluent.io/cloud/current/ai/real-time-context-engine/lightning-queries.html) are enabled on a Kafka topic. It is even possible to use Flink SQL
    ```sql
    ALTER TABLE table_name SET (
        'confluent.lightning-mode' = 'NONE' | 'LOAD_ON_FIRST_READ' | 'ALWAYS_LOADED'
    );
    ```
    * LOAD_ON_FIRST_READ: the data gets loaded into memory and Query processes are provisioned on the first query, and stay up for some time.
    * ALWAYS_LOADED: the system proactively maintains the table state in the memory of the different distributed servers

Internal service loads data from Kafka and Iceberg tables, prepare and optimize the user's queries, runs once and returns an output. It supports millisecond response times and high concurrency lookups.

This is supported in the AI Agent querying via the MCP.

### Some constraints

* Compact table leads to query in upsert semantic
* Structured **key schemas** (Avro, Protobuf) are not supported in upsert mode, only raw.
* AI agents need Global API key to access all Confluent Cloud resources
* RTCE authenticates MCP requests with HTTP Basic authentication, a Base64-encoded token built with API KEY and SECRET
* [Schema evolution constraints in Confluent Cloud.](https://docs.confluent.io/cloud/current/lightning-tables/schema-evolution.html#schema-evolution-for-lightning-tables-in-ccloud)
* there is a rate limit on the ingress API call per IP client: 50 requests/sec and 1,000/min. Teams sharing an egress IP therefore share that bucket.
* API queries have no fixed row limit, though callers can set max_result_rows. Results exceeding the maximum result size fail rather than return partially.

