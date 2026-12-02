# Flink to MongoDB sink

> Sink data directly from Apache Flink to MongoDB with the Flink MongoDB connector, using the Java Table API. The demonstration presents different architectures

## No Kafka

* The Apache Flink and mongodb components view use pure java run time. No Kafka involved.
![](./docs/components.drawio.png)

* [This demonstration uses the Flink Mongodb connector](https://nightlies.apache.org/flink/flink-docs-stable/docs/connectors/datastream/mongodb/)
* Using a Flink Mongo Connector as sink, will avoid one hop to kafka persistence for the sink
* Flink Mongodb connector is on Flink 1.20+. 
* Sink connector supports batching write, default of 1000 write operations to flush the buffer. EXACTLY_ONCE guarantee is not supported yet. So flink does not wait before the checkpoint was triggered have been successfully acknowledged by MongoDB, before proceeding to process more records sent to the sink.

The simplest job creates records with datagen, and do some simplem aggregation or write the raw orders directly to Mongodb:

![](./docs/flink-job.png)

Colllections are automatically created by Flink connector, and visibles as documents

![](./docs/mongodb-coll.png)


The demo shows the two write modes of the Flink MongoDB sink:

- with a `PRIMARY KEY` in the table DDL, the connector **upserts** (the key becomes the document `_id`);
- without a primary key, the connector **inserts** only.

## Kafka source - Flink statefull processing - Flink Sink

A more realistic deployment, comes when source records are persusted in Kafka topics with n partitions, processed by Flink, and the sink to Mongo. 

![](./docs/kafka-flink-mong.drawio.png)

## Deployment

- **[oss-flink/](oss-flink/)**: Docker Compose (Apache Flink 1.20.5, MongoDB 8.0) and the Java Table API job. Implemented.
- **[cp-flink/](cp-flink/)**: Kubernetes. Stub only.

## Prerequisites

- Docker with the Compose plugin, or Apple's `container`
- Java 17 and Maven
- Flink 1.20.x: the MongoDB connector is released per Flink minor version, and the latest release (`2.0.0-1.20.0`) targets 1.20.

## How to run

See [oss-flink/README.md](oss-flink/README.md).

## An extended view

Based on this integration we can extends to support an high-level throughput for transaction propagations, enrichement, filtering and persistence to a document-based persistence.
