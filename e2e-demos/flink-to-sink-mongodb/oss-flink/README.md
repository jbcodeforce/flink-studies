# OSS Flink: Table API to MongoDB

Container based stack with Apache Flink 1.20.5 (JobManager + TaskManager) and MongoDB 8.0. There is no Kafka: the job generates orders with the `datagen` connector.

## Versions

| Component | Version | Note |
|---|---|---|
| Flink | 1.20.5 (`flink:1.20.5-scala_2.12-java17`) | |
| Flink MongoDB SQL connector | `2.0.0-1.20.0` | Latest release on Maven Central; there is no release for Flink 2.x yet |
| MongoDB | 8.0 | |
| Java | 17 | |

## Run it

### Apple Container
Recall that: `container` runs every container inside its own lightweight virtual machine (VM). Rather than using a shared bridge network with automatic short-name resolution, it relies on vmnet and an embedded DNS service. Direct container-to-container communication is only supported on macOS 26 (Tahoe) and later. Every container receives its own dedicated IP address (`container inspect <name>`)

To reach containers by name (from both your Mac and other containers), you must configure the embedded DNS service.
```sh
sudo container system dns create test
# This will add rules under /etc/resolver/
```

Set the default domain for the container runtime in ~/.config/container/config.toml 
```toml
[dns]
domain = "test"
```

Once you set up a [dns] domain, every container's internal DNS resolver is automatically configured to query Apple's embedded DNS server. Containers on the same network can talk to each other freely, while containers on different networks are completely isolated from one another.

For `container` based deployment: `start-containers.sh` mounts table-api-java/target at /jobs, read-only. That matches the `./table-api-java/target:/jobs:ro` volume in docker-compose.yaml.

```sh
cd e2e-demos/flink-to-sink-mongodb/oss-flink
cp .env.example .env      # then set MONGO_PASSWORD (the Makefile does this for you if .env is missing)
make build                # mvn package -> table-api-java/target/mongo-sink-job.jar
make container-up         # Flink UI on http://localhost:8081, MongoDB on localhost:27017
# same as 
./start-containers.sh
make container-submit               # flink run -d /jobs/mongo-sink-job.jar
make container-verify               # counts and sample documents from MongoDB
make container-down                 # stop and delete the volume
```

### Docker compose
* For docker compose based deployment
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

After a few seconds, `make verify` or `make container-verify` shows:

- `orders_raw` count growing by about 5 per second.
- `customer_totals` with exactly 10 documents (`_id` = customer id), whose `order_count` and `total_amount` keep increasing.

```json
orders_raw count: 481
customer_totals count: 10
[
  {
    _id: 1,
    customer_id: 1,
    order_count: Long('46'),
    total_amount: 11364.202535757453
  },
  {
    _id: 2,
    customer_id: 2,
    order_count: Long('47'),
    total_amount: 11508.603068636156
  },
  {
    _id: 3,
    customer_id: 3,
    order_count: Long('49'),
    total_amount: 11879.085984069317
  },
  {
    _id: 4,
    customer_id: 4,
    order_count: Long('52'),
    total_amount: 13787.257610426892
  },
  {
    _id: 5,
    customer_id: 5,
    order_count: Long('48'),
    total_amount: 12186.630584759023
  }
]
```

## Connector options used

| Option | Value | Meaning |
|---|---|---|
| `uri` | from `MONGO_URI` | MongoDB connection string |
| `database` / `collection` | `shop` / table specific | Target |
| `sink.buffer-flush.max-rows` | 100 | Flush after this many buffered rows |
| `sink.buffer-flush.interval` | 2s | Flush at least this often |

Other options (`sink.max-retries`, `sink.retry.interval`, `sink.parallelism`, `sink.delivery-guarantee`) are documented in the [MongoDB SQL connector page](https://nightlies.apache.org/flink/flink-docs-release-1.20/docs/connectors/table/mongodb/).
