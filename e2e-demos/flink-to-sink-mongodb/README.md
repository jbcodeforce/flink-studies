# Flink to MongoDB sink

> Sink data directly from Apache Flink to MongoDB with the Flink MongoDB connector, using the Java Table API. No Kafka involved.

```mermaid
flowchart LR
    G[datagen orders] --> A[group by customer_id]
    A --> S1[(MongoDB customer_totals - upsert)]
    G --> S2[(MongoDB orders_raw - append)]
```

The demo shows the two write modes of the Flink MongoDB sink:

- with a `PRIMARY KEY` in the table DDL, the connector **upserts** (the key becomes the document `_id`);
- without a primary key, the connector **inserts** only.

## Deployment

- **[oss-flink/](oss-flink/)**: Docker Compose (Apache Flink 1.20.5, MongoDB 8.0) and the Java Table API job. Implemented.
- **[cp-flink/](cp-flink/)**: Kubernetes. Stub only.

## Prerequisites

- Docker with the Compose plugin
- Java 17 and Maven
- Flink 1.20.x: the MongoDB connector is released per Flink minor version, and the latest release (`2.0.0-1.20.0`) targets 1.20.

## How to run

See [oss-flink/README.md](oss-flink/README.md).
