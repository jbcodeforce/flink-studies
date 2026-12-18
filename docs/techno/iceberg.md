# [Apache Iceberg](https://iceberg.apache.org/docs/latest/) and [Polaris](https://github.com/apache/polaris)

???- info "Version"
    Updated 12/17/2026 - Fix typos and grammar. Integrate deeper dive.

[Apache Iceberg](https://iceberg.apache.org/docs/latest/) is an open table format for huge analytic datasets. It becomes a specifications and a set of libraries to standardize how to represent a table as a set of metadata and data files. The libraries support a protocol to manipulate theses file safely.

## Concepts

* Iceberg adds tables to compute engines such as Spark, Trino, PrestoDB, Flink, Hive and Impala.
* It works just like a SQL table on cloud object storage.
* Iceberg solves correctness problems in eventually-consistent cloud object stores.
* It supports ten of petabytes of data, with potentials schema changes: column add, drop, rename, update, reorder, and certain data types upgrades. Tables are partitionned, and partition informations are saved in metadata layer. All files are linked to each other through a hierarchy of pointers

* All files are immutable. The only data that is modified is what file the current metadata pointer points to. The Upsert/Retract operations are expensive. 

* It supports 'time travel' to go back to older version of the data.

    ```sql
    SELECT * FROM iceberg_taxi_parquet
    FOR SYSTEM_TIME AS OF (current_timestamp — interval ‘1’ hour)
    ```

Iceberg has several catalog back-ends that can be used to track tables, like JDBC, Hive MetaStore and Amazon Glue.

There’re 3 layers for Iceberg:

1. **Catalog** layer: Hive or Path based catalogs. Catalog runs as a service, handles CRUD operations, feeds metadata to the compute engines. It also manages transaction. 
1. **Metadata** layer: Each CRUD operation will generate a new metadata file which contains all the metadata info of table, including the schema of table, all the historical snapshots until now. Each version of snapshot has one manifest list file. Manifest file can be shared cross snapshot files and contains a collection of data files which store the table data.
1. **Data** Layer: parquet files which contain all the historical data, including newly added records, updated record and deleted records.

Catalog becomes the source of truth of the data.

* When a table is created, Iceberg creates a directory with the name of the table, and then it creates a metadata folder which contains all the metadata info. 
* When records are added to the table, Iceberg creates one parquet file for each record. A new version of metadata file is created with information about a manifest list file (in avro format), which itself points to one manifest file which points to the parquet files
* When updating record, Iceberg creates snapshot to keep information of the new manifest file created for the update. The previous record is marked as deleted.
Developers may query the history table of the database main table to see the different snapshots.

<figure markdown='span'>
![](./diagrams/flink-polaris-iceberg.drawio.png){ width=800}
</figure>

### Polaris

[Polaris](https://github.com/apache/polaris/blob/apache-polaris-1.9.1/site/content/in-dev/unreleased/_index.md) is a catalog that serves the Iceberg REST protocol and adds RBAC and credential vending. The catalog logic lives behind HTTP so a single client implementation works with any compliant server: ([See Iceberg product documentation.](https://github.com/apache/iceberg/blob/apache-iceberg-1.12.0/docs/docs/rest-catalog.md)), and the [API Spec](https://github.com/apache/iceberg/blob/apache-iceberg-1.12.0/open-api/rest-catalog-open-api.yaml).

A Catalog is a hierarchy of namespaces. Namespace includes table/views and access policies. They may be externals, managed by an other system, or internal to Polaris. Catalog federation is possible,it is disabled by default behind `ENABLE_CATALOG_FEDERATION`.

For RBAC, privileges are never granted to a principal role directly: they are granted to a catalog role (scoped to one catalog), and catalog roles are granted to principal roles.

The catalog  persistence may be in-memory, PostgreSQL/JDBC (recommended for production), MongoDB, DynamoDB (experimental). [See metastores doc.](https://github.com/apache/polaris/blob/apache-polaris-1.9.1/site/content/in-dev/unreleased/metastores/_index.md)


### Benefits

| Benefit | Evidence | Source |
| --- | --- | --- |
| Open interoperability: one table format, one catalog protocol | Catalog logic behind a standard HTTP API; any compliant client works with any compliant server | [rest-catalog](https://github.com/apache/iceberg/blob/apache-iceberg-1.12.0/docs/docs/rest-catalog.md) |
| Multi-engine access to the same tables | Polaris: "centralized, secure read and write access ... across different REST-compatible query engines" | [Polaris overview](https://github.com/apache/polaris/blob/apache-polaris-1.9.1/site/content/in-dev/unreleased/_index.md) |
| Centralized governance / RBAC | Principals, principal roles, catalog roles, privileges on catalog/namespace/table/view/policy; optional external PDP | [access-control](https://github.com/apache/polaris/blob/apache-polaris-1.9.1/site/content/in-dev/unreleased/managing-security/access-control.md) |
| Credential vending (no long-lived storage keys in engines) | Short-lived table-scoped credentials in load-table response; refresh endpoint | [vended-credentials](https://github.com/apache/polaris/blob/apache-polaris-1.9.1/site/content/in-dev/unreleased/vended-credentials.md), [rest-protocol](https://github.com/apache/iceberg/blob/apache-iceberg-1.12.0/docs/docs/rest-protocol.md) |
| No vendor lock-in | Both are ASF projects, Apache-2.0; spec and REST OpenAPI are public; storage in your own bucket; federation of other REST catalogs | [spec](https://github.com/apache/iceberg/blob/apache-iceberg-1.12.0/format/spec.md), [federation](https://github.com/apache/polaris/blob/apache-polaris-1.9.1/site/content/in-dev/unreleased/federation/iceberg-rest-federation.md) |
| Streaming + batch unification | Same table read in batch (`execution.runtime-mode=batch`) and streaming (`streaming=true`), and written from both modes | [flink-queries](https://github.com/apache/iceberg/blob/apache-iceberg-1.12.0/docs/docs/flink-queries.md), [Iceberg-flink](https://github.com/apache/iceberg/blob/apache-iceberg-1.12.0/docs/docs/flink.md) |
| Correct concurrent writes on object stores | Optimistic concurrency with atomic pointer swap gives serializable isolation; readers unaffected by in-flight writes | [spec](https://github.com/apache/iceberg/blob/apache-iceberg-1.12.0/format/spec.md) |
| Time travel | `snapshot-id`, `as-of-timestamp`, branch, tag read options; `$snapshots`, `$history`, `$files` metadata tables | [flink-configuration](https://github.com/apache/iceberg/blob/apache-iceberg-1.12.0/docs/docs/flink-configuration.md), [flink-queries.md](https://github.com/apache/iceberg/blob/apache-iceberg-1.12.0/docs/docs/flink-queries.md) |
| Schema and partition evolution | Full schema and partition spec evolution. Flink exposes column ALTERs only| [spec](https://github.com/apache/iceberg/blob/apache-iceberg-1.12.0/format/spec.md), [flink-ddl](https://github.com/apache/iceberg/blob/apache-iceberg-1.12.0/docs/docs/flink-ddl.md) |
| Exactly-once streaming ingestion into lakehouse tables | Aligned checkpoints + checkpoint-bound commit | [flink-writes](https://github.com/apache/iceberg/blob/apache-iceberg-1.12.0/docs/docs/flink-writes.md) |
| Server-side features available to all clients | Server-side conflict resolution, multi-table commit, scan planning, idempotent commit retries are protocol features | [rest-protocol](https://github.com/apache/iceberg/blob/apache-iceberg-1.12.0/docs/docs/rest-protocol.md) |


## Flink Integration

* Apache Flink is the compute engine that can read and write the tables through the Iceberg Flink connector. It never talks to Polaris storage layer directly, but calls the REST catalog for table metadata and commits, then reads/writes Parquet and metadata files on S3/ADLS/GCS itself
* Here is an example of catalog defined from Flink to Polaris Catalog (See [Flink catalogs doc](https://github.com/apache/iceberg/blob/apache-iceberg-1.12.0/docs/docs/flink.md)):
    ```sql
    CREATE CATALOG polaris WITH (
        'type' = 'iceberg',
        'catalog-type' = 'rest',
        'uri' = '${POLARIS_URI}/api/catalog',
        'warehouse' = '${POLARIS_CATALOG}',
        'credential' = '${FLINK_CLIENT_ID}:${FLINK_CLIENT_SECRET}',
        'scope' = 'PRINCIPAL_ROLE:ALL',
        'io-impl' = 'org.apache.iceberg.aws.s3.S3FileIO',
        's3.endpoint' = '${S3_ENDPOINT}',
        's3.path-style-access' = 'true',
        's3.access-key-id' = '${S3_ACCESS_KEY}',
        's3.secret-access-key' = '${S3_SECRET_KEY}',
        'client.region' = '${S3_REGION}'
    );

    USE CATALOG polaris;
    ```

* Flink commits to Iceberg once per successful checkpoint (aligned, exactly-once). The checkpoint interval is therefore the table commit interval and the snapshot cadence. Sink creation throws an exception if unaligned checkpointing is enabled. See [flink-writes documentatrion](https://github.com/apache/iceberg/blob/apache-iceberg-1.12.0/docs/docs/flink-writes.md).


### Request flow

```mermaid
sequenceDiagram
    participant F as Flink (JM + TMs, Iceberg connector)
    participant P as Polaris (Iceberg REST, RBAC)
    participant S as Object storage (S3/ADLS/GCS)
    F->>P: POST /v1/oauth/tokens (client credentials) -> bearer token
    F->>P: GET /v1/config?warehouse=catalog
    F->>P: GET table (X-Iceberg-Access-Delegation: vended-credentials)
    P->>P: authorize (principal role -> catalog role -> privilege)
    P-->>F: metadata location + config + storage-credentials (scoped, short-lived)
    F->>S: read metadata.json, manifest list, manifests, data files (vended creds)
    F->>S: write Parquet data / delete files per checkpoint (TaskManagers)
    F->>P: POST update table (requirements + updates) on checkpoint complete
    P-->>F: 200 new metadata location, or 409 CommitFailed (client may retry)
```

Notes on each hop:

- Auth: Iceberg REST clients support `rest.auth.type` of none/basic/oauth2/sigv4/google; `credential=client_id:client_secret` is exchanged via the OAuth2 client-credentials flow, `scope` defaults to `catalog` ([see rest-catalog documentation](https://github.com/apache/iceberg/blob/apache-iceberg-1.12.0/docs/docs/rest-catalog.md)). The spec recommends an external OAuth server ([rest-catalog-open-api.yaml](https://github.com/apache/iceberg/blob/apache-iceberg-1.12.0/open-api/rest-catalog-open-api.yaml)). Polaris supports external IdPs (`managing-security/external-idp`, not read: unverified detail).
- Credential vending: header `X-Iceberg-Access-Delegation` (`vended-credentials`, `remote-signing`, `none`); the server returns `storage-credentials` in the load-table response; clients must check them before `config` credentials; a credentials endpoint (`GET .../tables/{table}/credentials`) lets long-running jobs refresh (See [the rest-protocol document](https://github.com/apache/iceberg/blob/apache-iceberg-1.12.0/docs/docs/rest-protocol.md), [REST spec](https://github.com/apache/iceberg/blob/apache-iceberg-1.12.0/open-api/rest-catalog-open-api.yaml)). The Iceberg Java client forwards any catalog property prefixed `header.` as an HTTP header ([RESTUtil.configHeaders](https://github.com/apache/iceberg/blob/apache-iceberg-1.12.0/core/src/main/java/org/apache/iceberg/rest/RESTUtil.java)), so `'header.X-Iceberg-Access-Delegation'='vended-credentials'` in `CREATE CATALOG` is the expected Flink setting.
- Polaris vending: on S3 it calls STS `AssumeRole` with an inline session policy scoped to the table locations and operations the caller may perform. Azure uses user-delegation SAS, GCS uses downscoped Credential Access Boundary tokens. If vending is requested but impossible (e.g. `stsUnavailable: true`), Polaris answers `400`. A client with its own keys omits the header or sends `none`.
- Commit path: a commit sends requirements (assertions such as `assert-ref-snapshot-id`) and updates. Multi-table atomic commit endpoint exists (`POST /v1/{prefix}/transactions/commit`) but engines commit tables individually today. Writers are optimistic: the metadata pointer swap fails if the base version changed.

### Flink semantics on Iceberg
- Checkpoint-to-commit: writers flush files at the checkpoint and then the Iceberg commit happens in the `notifyCheckpointComplete` callback. A commit can fail while the checkpoint succeeds, so alert on `elapsedSecondsSinceLastSuccessfulCommit`. The last committed checkpoint id is kept in the snapshot summary (`flink.job-id`; `flink.sink-id` for the SinkV2 sink) and uncommitted data is staged as temporary files; expiring that snapshot or deleting young orphan files "could possibly corrupt the state of the Flink job".
- Upsert semantic is supported for v2 table with primary key and the properties `write.upsert.enabled=true` (table) or `upsert-enabled`. INSERT OVERWRITE and UPSERT are mutually exclusive. The partition source columns must be part of the equality fields. Upsert is implemented with equality deletes (see [flink-queries](https://github.com/apache/iceberg/blob/apache-iceberg-1.12.0/docs/docs/flink-queries.md), and the [spec](https://github.com/apache/iceberg/blob/apache-iceberg-1.12.0/format/spec.md)). INSERT OVERWRITE is batch only.
- Batch read and time travel: `snapshot-id` and `as-of-timestamp` read options "for time travel in batch mode"; branches and tags via `'branch'` / `'tag'` options [flink-configuration](https://github.com/apache/iceberg/blob/apache-iceberg-1.12.0/docs/docs/flink-configuration.md).
- Streaming read: `/*+ OPTIONS('streaming'='true','monitor-interval'='1s') */` with `SET table.dynamic-table-options.enabled=true`; default `starting-strategy` is `INCREMENTAL_FROM_LATEST_SNAPSHOT`, `TABLE_SCAN_THEN_INCREMENTAL` does a full scan then increments; `start-snapshot-id` is exclusive. 
- Compaction/maintenance: batch action `Actions.forTable(t).rewriteDataFiles().execute()`; streaming `TableMaintenance` API (ExpireSnapshots, RewriteDataFiles, DeleteOrphanFiles) needs a `TriggerLockFactory` (JDBC or ZooKeeper) to serialise tasks ([flink-maintenance.md](https://github.com/apache/iceberg/blob/apache-iceberg-1.12.0/docs/docs/flink-maintenance.md)). Spark-free maintenance is therefore possible, but only through Java API/DataStream, not SQL (no `CALL` procedures found in the Flink docs: unverified absence).

### Limitations and caveats

#### Flink connector
- Flink doesn't support partitioning by a function on columns. `ALTER TABLE` cannot change partition fields, watermarks or computed columns. Iceberg tables cannot define computed columns/watermarks ([flink-ddl](https://github.com/apache/iceberg/blob/apache-iceberg-1.12.0/docs/docs/flink-ddl.md)). Partition evolution must be done by another engine (e.g. Spark).
- `INSERT OVERWRITE` is batch only ([flink](https://github.com/apache/iceberg/blob/apache-iceberg-1.12.0/docs/docs/flink.md)). Unsupported type mappings: timestamp with zone, interval, raw, etc.; `variant` Flink 2.x only.
- Streaming source reads appends only, no CDC read; a table written with upsert/deletes cannot be consumed as a changelog ([ContinuousSplitPlannerImpl](https://github.com/apache/iceberg/blob/apache-iceberg-1.12.0/flink/v2.3/flink/src/main/java/org/apache/iceberg/flink/source/enumerator/ContinuousSplitPlannerImpl.java)).
- Default streaming start is the latest snapshot, so earlier data is skipped unless `TABLE_SCAN_THEN_INCREMENTAL` or `start-snapshot-id` is set.
- Source parallelism is inferred from split count (`table.exec.iceberg.infer-source-parallelism`, default true, max 100); can over-ask slots.
- SinkV2 `IcebergSink` is currently an experimental feature. Dynamic sink does not support RANGE distribution.
- Unaligned checkpoints are rejected by the sink.

#### Small files and maintenance:
- One snapshot and at least one file set per checkpoint: short intervals create many small files and snapshots. 
- Upsert adds equality delete files that slow reads until compacted; `convertEqualityDeletes` needs format v3 and a staging branch, and "avoid continuous concurrent writers" ([flink-maintenance](https://github.com/apache/iceberg/blob/apache-iceberg-1.12.0/docs/docs/flink-maintenance.md)).
- Compaction, snapshot expiry, orphan cleanup are the operator's job: Polaris only stores policies. 
- Flink maintenance needs a shared lock (JDBC/ZooKeeper) and exposes no SQL procedures only Java.
- Expiring snapshots or deleting recent orphan files can break a running Flink job's recovery.

#### Catalog / Polaris:
- Polaris `in-memory` persistence is test only; use PostgreSQL for production ([metastores](https://github.com/apache/polaris/blob/apache-polaris-1.9.1/site/content/in-dev/unreleased/metastores/_index.md)).
- Credential vending needs STS (S3) support in the object store; Polaris does not implement remote signing ([vended-credentials](https://github.com/apache/polaris/blob/apache-polaris-1.9.1/site/content/in-dev/unreleased/vended-credentials.md)).
- RBAC enforcement assumes a directory per table and a layout matching the namespace hierarchy ([overview](https://github.com/apache/polaris/blob/apache-polaris-1.9.1/site/content/in-dev/unreleased/_index.md)).
- Catalog properties and table properties are readable by clients: no secrets there ([entities](https://github.com/apache/polaris/blob/apache-polaris-1.9.1/site/content/in-dev/unreleased/entities.md)).
- External (federated) catalogs: read-only in Polaris and sub-catalog RBAC is off by default (overview, federation index). Federation is a feature flag, off by default.

## Local Studies

The [code/iceberg](https://github.com/jbcodeforce/flink-studies/tree/master/code/iceberg) folder includes some demonstrations and studies. 

* [Iceberg tables with Apache Polaris and Flink SQL](https://github.com/jbcodeforce/flink-studies/tree/master/code/iceberg/oss-flink): car-rides dimensions, fact, enriched join and aggregates, all in Flink SQL on a Polaris catalog, no Spark. The demonstration illustrates:
    * Iceberg table format v2, Parquet, snapshots
    * Polaris RBAC (principal/principal role/catalog role/privilege)
    * Checkpoint-bound exactly-once commit - 10s frequency
    * Streaming read
    * Upsert / equality deletes on dims and aggregates

## Interresting content

* [Getting started](https://iceberg.apache.org/docs/latest/getting-started/)
* [Icebert and Spark quickstart with local docker compose](https://iceberg.apache.org/spark-quickstart/)
* [Apache Polaris](https://polaris.apache.org/releases/1.9.1/)
* [PyIceberg](https://py.iceberg.apache.org/)
* [Medium article to use Iceberg with AWS Glue, and Athena.](https://medium.com/snowflake/creating-and-managing-apache-iceberg-tables-using-serverless-features-and-without-coding-14d2198cf5b5)
* The Polaris project ships its own Flink getting-started guide using `'catalog-impl'='org.apache.iceberg.rest.RESTCatalog'` ([Polaris Flink guide](https://github.com/apache/polaris/blob/apache-polaris-1.9.1/site/content/guides/flink/index.md))
