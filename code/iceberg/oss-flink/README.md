# Iceberg and Polaris on oss-flink

## Goal

Create Iceberg tables from Flink SQL in an Apache Polaris **Catalog**, write dimensions, a fact and an enriched join to them, aggregate by reading an Iceberg table as a stream, and prove the result with exact numbers. Spark is not used.

## Status

Ready. Validated 2026-12-17 from a clean state, `make reset up setup ingest wait-ingest aggregate validate` ending in `VALID`, on both runtimes: Apple `container` (macOS) and Docker Compose (on a Colima VM).

## Implementation approach

- **Stack** (one virtual network): Flink 2.3.1 (one JobManager, one TaskManager with 8 slots, parallelism 1) in an image that adds `iceberg-flink-runtime-2.3`, `iceberg-aws-bundle` (version 1.12.0) and the Hadoop client classes the Iceberg Flink catalog loads; Apache Polaris 1.9.1 (REST **Catalog**, in-memory persistence); RustFS as the S3 store (bucket `warehouse`).
- `docker-compose.yaml` is the reference topology. `start-containers.sh` is a hand translation for the Apple `container` CLI: Compose wins on any difference. `make up` picks the runtime (`RUNTIME=compose|container`, default `container` on macOS when the CLI exists).
- **Catalog and security**: `make setup` (`lab.py setup`) creates the catalog `shop_catalog` (S3 storage, path style, `stsUnavailable`), a principal `flink_svc` with a principal role, a catalog role holding `CATALOG_MANAGE_CONTENT`, and the namespace `shop`. Flink authenticates with the OAuth2 client credentials of `flink_svc`, never with root. The credentials are written to the gitignored `output/flink_svc.env`. RustFS cannot vend credentials, so Flink holds static S3 keys.
- **Sources** (Flink `default_catalog`, `datagen`, bounded): `ddl.src_*.sql`.
- **Iceberg tables** (catalog `polaris`, namespace `shop`, format version 2): `ddl.<table>.sql`. `dim_customers` and `dim_drivers` are upsert tables (primary key, `write.upsert.enabled`), `fact_rides` and `dim_enriched_rides` are append tables, `agg_driver_stats` and `agg_customer_stats` are upsert tables.
- **Jobs**, one `dml.<name>.sql` each, merged by stage into `run1.sql` (four jobs) and `run2.sql` (two jobs) by `render.py`, which also fills the `${...}` placeholders from `.env` and `output/*.env`:
  - the dimensions and `fact_rides` copy their source;
  - `dim_enriched_rides` is a regular streaming join of the three sources, with `table.exec.state.ttl`. The Iceberg dimensions are not the join side: the Iceberg connector has no lookup join;
  - the aggregates read `dim_enriched_rides` from Iceberg with `'streaming'='true'` and `'starting-strategy'='TABLE_SCAN_THEN_INCREMENTAL'` (the whole table, then every new snapshot), and upsert per driver and per customer (favourite pickup zone is a top-1 over per-zone counts).
- Iceberg commits on a Flink checkpoint, so the session checkpoints every 10 s: tables get one snapshot per checkpoint.

### Known limitations and tricks

- An Iceberg streaming source reads appended snapshots only and ignores deletes: an upsert table cannot be consumed as a stream, hence the append-only `dim_enriched_rides` between the facts and the aggregates.
- Without `starting-strategy`, a streaming read starts at the latest snapshot and misses what was written before the job started. An unknown hint key is ignored silently, so a typo gives wrong totals, not an error.
- Schema evolution with `ALTER TABLE` is limited in Flink for Iceberg: not shown.
- Polaris keeps its state in memory: run `make setup` after every `make up`.
- On an Apple `container` network, containers do not resolve each other by name and a reverse DNS lookup takes 10 s, which equals Flink's slot timeout and fails every job deployment. `start-containers.sh` uses container IPs for the endpoints (`output/endpoints.env`) and maps all container IPs in `/etc/hosts` of the Flink containers.
- `table.exec.iceberg.infer-source-parallelism=false`: the source would otherwise ask for one slot per file split.

## How to run

Prerequisites: Docker with Compose, or the Apple `container` CLI; `make`; `python3`; `curl`. Optional: `cp .env.example .env` to change `ROWS`, `RATE`, `N_CUSTOMERS`, `N_DRIVERS` or the credentials (the dummy values are lab only).

```sh
cd code/iceberg/oss-flink
make up              # builds the Flink image, starts RustFS, Polaris, Flink (Flink UI http://localhost:8081)
make setup           # Polaris: catalog, principal flink_svc, roles, grants, namespace
make ingest          # run1.sql: dim_customers, dim_drivers, fact_rides, dim_enriched_rides
make wait-ingest     # the four jobs finish by themselves (bounded sources)
make aggregate       # run2.sql: agg_driver_stats, agg_customer_stats (run until cancelled)
make validate        # checks, time travel, Polaris and bucket checks, then cancels the aggregate jobs
make sql             # optional: interactive SQL client on the Polaris catalog
make down            # remove the containers; make reset also deletes output/
```

Useful queries in `make sql`: `SELECT * FROM `fact_rides$snapshots`;` and `SELECT * FROM fact_rides /*+ OPTIONS('snapshot-id'='<id>') */;`.

## How to validate

`make validate` renders the sources with a very high `RATE` so the batch reads do not wait, then runs `tests/validate.sql` in batch mode. It retries until the aggregate jobs have caught up. It prints `chk | expected | actual | status` and requires all 11 to PASS:

| Check | Meaning |
| --- | --- |
| `fact_rides_rows`, `enriched_rides_rows` | `ROWS` rows each: no ride lost by the write or the join |
| `dim_customers_rows`, `dim_drivers_rows` | one row per key |
| `fare_cents_*_vs_source` (4) | total fare in cents equals the source total in the fact, the enriched table and both aggregates |
| `agg_driver_rows_unique_rides`, `agg_customer_rows_unique_rides` | one row per key, per-key ride counts add up to `ROWS` |
| `fact_rides_snapshots_gt_1` | the `$snapshots` metadata table shows several commits |

Then it reads `fact_rides` at its first snapshot (time travel: some rides, not all), asks Polaris through the REST API for the six tables of `shop` and lists the bucket for Parquet and metadata files. It ends with `VALID`.
