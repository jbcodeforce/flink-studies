# OSS Flink: Table API to MongoDB

Docker Compose stack with Apache Flink 1.20.5 (JobManager + TaskManager) and MongoDB 8.0. There is no Kafka: the job generates orders with the `datagen` connector.

## Versions

| Component | Version | Note |
|---|---|---|
| Flink | 1.20.5 (`flink:1.20.5-scala_2.12-java17`) | |
| Flink MongoDB SQL connector | `2.0.0-1.20.0` | Latest release on Maven Central; there is no release for Flink 2.x yet |
| MongoDB | 8.0 | |
| Java | 17 | |

## Run it

```sh
cd e2e-demos/flink-to-sink-mongodb/oss-flink
cp .env.example .env      # then set MONGO_PASSWORD (the Makefile does this for you if .env is missing)
make build                # mvn package -> table-api-java/target/mongo-sink-job.jar
make up                   # Flink UI on http://localhost:8081, MongoDB on localhost:27017
make submit               # flink run -d /jobs/mongo-sink-job.jar
make verify               # counts and sample documents from MongoDB
make down                 # stop and delete the volume
```

Ports are bound to `127.0.0.1` only. Credentials are read from `.env`, which is git-ignored.

## What the job does

[`MongoSinkTableJob`](table-api-java/src/main/java/flink/studies/e2e/mongodb/MongoSinkTableJob.java):

1. `orders`: `datagen` source, 5 rows/s, `customer_id` between 1 and 10. `order_id` uses the `sequence` kind up to 100000, so the job finishes after about 5.5 hours. The sequence is kept in checkpoint state, and a much larger range exceeds the 5 MB limit of the default memory checkpoint storage and makes the job restart in a loop.
2. `customer_totals`: MongoDB sink **with** `PRIMARY KEY (customer_id)`. The group-by aggregate produces updates, and the connector writes them in **upsert** mode (the key becomes the document `_id`).
3. `orders_raw`: MongoDB sink **without** a primary key. The connector works in **append** (insert) mode and MongoDB generates `_id`.
4. Both inserts run as one job through a `StatementSet`. Checkpointing is enabled every 10 s because the sink flushes on checkpoint.

## Expected result

After a few seconds, `make verify` shows:

- `orders_raw` count growing by about 5 per second.
- `customer_totals` with exactly 10 documents (`_id` = customer id), whose `order_count` and `total_amount` keep increasing.

## Connector options used

| Option | Value | Meaning |
|---|---|---|
| `uri` | from `MONGO_URI` | MongoDB connection string |
| `database` / `collection` | `shop` / table specific | Target |
| `sink.buffer-flush.max-rows` | 100 | Flush after this many buffered rows |
| `sink.buffer-flush.interval` | 2s | Flush at least this often |

Other options (`sink.max-retries`, `sink.retry.interval`, `sink.parallelism`, `sink.delivery-guarantee`) are documented in the [MongoDB SQL connector page](https://nightlies.apache.org/flink/flink-docs-release-1.20/docs/connectors/table/mongodb/).
