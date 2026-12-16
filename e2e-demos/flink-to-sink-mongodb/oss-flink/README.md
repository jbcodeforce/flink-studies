# OSS Flink: Table API to MongoDB

## Goal

Write generated orders from a Flink Table API job to MongoDB with the Flink MongoDB connector: every order appended to `orders_raw` (insert mode) and per-customer totals upserted into `customer_totals`. Container based stack with Apache Flink 1.20.5 (JobManager + TaskManager) and MongoDB 8.0. There is no Kafka: the job generates orders with the `datagen` connector.

## Status

Ready. Runs with Docker Compose or Apple `container` on a laptop; no Confluent component is needed. The measurements in [Performance](#performance) come from this stack and are not comparable with the `cp-flink` variant, which uses another connector major version.

## Implementation approach

- **No Terraform.** `docker-compose.yaml` (or `start-containers.sh` for Apple `container`) starts Flink and MongoDB; the `Makefile` wraps build, submit and verify.
- **Application logic:** Table API Java job `MongoSinkTableJob` in `table-api-java/` (Maven, jar mounted read-only at `/jobs`). Performance scripts in `perf/`.
- **Credentials:** `MONGO_PASSWORD` in `.env` (git-ignored, created from `.env.example`).

## Versions

| Component | Version | Note |
|---|---|---|
| Flink | 1.20.5 (`flink:1.20.5-scala_2.12-java17`) | |
| Flink MongoDB SQL connector | `2.0.0-1.20.0` | Latest release on Maven Central; there is no release for Flink 2.x yet |
| MongoDB | 8.0 | |
| Java | 17 | |

## How to run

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

## How to validate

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

## Performance

`make perf-container` (or `make perf` with docker compose) measures throughput and latency of the sink for a list of target rates. Prerequisites: the stack is up and `make build` was run.

```sh
make perf-container                                   # RATES="100 1000 5000", 60 s each
RATES="1000 20000 50000" DURATION=40 make perf-container
FLUSH_INTERVAL=200ms RATES="50 1000" make perf-container   # trade throughput for latency
```

| Variable | Default | Meaning |
|---|---|---|
| `RATES` | `100 1000 5000` | Target orders/s, one run per value (the job generates `ROWS_PER_SECOND` in total) |
| `DURATION` / `WARMUP` | 60 / 20 | Sampling and warm-up seconds. Use `DURATION` of at least 30, the Flink REST metrics refresh every ~10 s |
| `PARALLELISM` | 1 | Parallelism of the job (the TaskManager has 4 slots) |
| `FLUSH_ROWS` / `FLUSH_INTERVAL` | 100 / 2s | MongoDB sink buffering (`sink.buffer-flush.*`) |
| `POLL_MS` | 100 | Poll period of the latency sampler, which is also its resolution |

For each rate, [`perf/perf.sh`](perf/perf.sh) resets the collections, submits the job with `ORDER_ID_KIND=random` (the `sequence` kind is limited to 100000 rows), waits for the warm-up, then samples:

- **Latency (Mongo side)**: [`perf/ingest-latency.js`](perf/ingest-latency.js) polls `orders_raw` every POLL_MS ms and computes `time the document became visible` minus `order_ts`. `order_ts` is set by the source, so the figure covers source, Flink, sink buffer, MongoDB write and visibility to a reader. It is an upper bound with `POLL_MS` resolution.
- **Throughput**: documents per second landing in Mongo, and records per second entering the sink operator (Flink counter `numRecordsIn`).
- **Saturation (Flink REST API)**: source backpressure %, busy % of the sink and of the `GroupAggregate` operator, `currentSendTime` of the sink, checkpoint duration.

`perf/perf.sh` takes RATES, DURATION, WARMUP, PARALLELISM, FLUSH_ROWS and FLUSH_INTERVAL.

### Reading the results

- Throughput is sustained while source backpressure stays close to 0 %. Backpressure growing and the aggregate operator reaching 100 % busy means the job is the bottleneck, not the generator.
- The latency is dominated by `sink.buffer-flush.interval` at low rate: with fewer than `max-rows` rows per interval, a row waits for the timer. Above `max-rows / interval` (50 rows/s with the defaults) the buffer fills first and latency drops to the write time.
- The Mongo sink has no exactly-once guarantee and does not wait for checkpoints, so checkpoint duration does not add to latency.

### Reference results

Measured on a laptop with Apple `container` (4 vCPU, 2 GB per Flink container, 1 GB MongoDB, single node, `PARALLELISM=1`, `orders_raw` append sink plus `customer_totals` upsert sink in the same job, 40 s per rate). The generator and both containers share the same machine, so treat them as an order of magnitude, not as a benchmark.

Default buffering (100 rows / 2 s):

| Target orders/s | Mongo ingest docs/s | Source backpressure % | Aggregate busy % | Latency p50 ms | p95 ms | p99 ms | Checkpoint p50 ms |
|---:|---:|---:|---:|---:|---:|---:|---:|
| 50 | 51 | 0 | 0 | 1089 | 2120 | 2176 | 15 |
| 1000 | 999 | 0 | 0 | 102 | 205 | 215 | 8 |
| 5000 | 4994 | 0 | 5 | 99 | 200 | 230 | 9 |
| 20000 | 19957 | 30 | 45 | 104 | 223 | 251 | 7 |
| 50000 | 53006 | 87 | 86 | 122 | 284 | 401 | 13 |
| 100000 | 88257 | 100 | 100 | 206 | 398 | 433 | 105 |

#### Takeaways:

- With parallelism 1, up to about 20000 orders/s is sustained with headroom. Around 50000 orders/s the `GroupAggregate` (the `customer_totals` branch) is 86 % busy and the source is backpressured, and at 100000 orders/s the plateau is about 88000 docs/s.
- Latency stays around 100 ms at p50 and 200-250 ms at p95 between 1000 and 20000 orders/s, then degrades under saturation.
- At very low rate the flush timer dominates: 50 orders/s gives about 1 s at p50 with a 2 s interval. With `FLUSH_INTERVAL=200ms` the same rate gives about 400 ms at p50 and 510 ms at p95, while at 1000 orders/s p95 grows from about 205 to about 380 ms because of the more frequent small writes.
- To go beyond the plateau, try a higher `PARALLELISM` (up to the 4 slots) and more memory or CPU for MongoDB. This was not measured. The container sizes are set in [`start-containers.sh`](start-containers.sh).

#### Caveats on the measure:

- The latency compares the clock of the TaskManager (source timestamp) with the clock of the mongo container (poll time). Both containers run on the same host, but a skew between their VMs is not measured and goes straight into the numbers. The sampler counts `negative latencies` as a sanity check: it was 0 in every run except one at 50000 orders/s (196 of about 2 million documents), which I did not investigate.
- Near saturation the figures are the least reliable: a poll that returns many documents reads them over a longer time, and the Flink throughput counters are only refreshed every ~10 s.
- The sweep was run once per rate. Repeat it and compare before drawing conclusions from differences of a few tens of ms.

## Connector options used

| Option | Value | Meaning |
|---|---|---|
| `uri` | from `MONGO_URI` | MongoDB connection string |
| `database` / `collection` | `shop` / table specific | Target |
| `sink.buffer-flush.max-rows` | 100 | Flush after this many buffered rows |
| `sink.buffer-flush.interval` | 2s | Flush at least this often |

Other options (`sink.max-retries`, `sink.retry.interval`, `sink.parallelism`, `sink.delivery-guarantee`) are documented in the [MongoDB SQL connector page](https://nightlies.apache.org/flink/flink-docs-release-1.20/docs/connectors/table/mongodb/).
