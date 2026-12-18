# Iceberg and Polaris on oss-flink

## Goal

Create Iceberg tables from Flink SQL in an Apache Polaris **Catalog**, write dimensions, a fact and an enriched join to them, aggregate by reading an Iceberg table as a stream, and prove the result with exact numbers. Spark is not used.

![](https://github.com/jbcodeforce/flink-studies/blob/master/docs/techno/diagrams/flink-polaris-iceberg.drawio.png)


## Status

Validated 2026-12-17 from a clean state, `make reset up setup ingest wait-ingest aggregate validate` ending in `VALID`, on both runtimes: Apple `container` (macOS) and Docker Compose (on a Colima VM).

## Implementation approach

- **Stack** (one virtual network): Flink 2.3.1 (one JobManager, one TaskManager with 8 slots, parallelism 1) in an image that adds `iceberg-flink-runtime-2.3`, `iceberg-aws-bundle` (version 1.12.0) and the Hadoop client classes the Iceberg Flink catalog loads; Apache Polaris 1.9.1 (REST **Catalog**, in-memory persistence); RustFS as the S3 store (bucket `warehouse`).
- `docker-compose.yaml` is the reference topology. `start-containers.sh` is a hand translation for the Apple `container` CLI: Compose wins on any difference. `make up` picks the runtime (`RUNTIME=compose|container`, default `container` on macOS when the CLI exists). Docker compose or `start-containers.sh` builds the flink docker image. 
- **Catalog and security**: `make setup`, which calls `lab.py setup`, creates the catalog `shop_catalog` (S3 storage, path style, `stsUnavailable`), a principal `flink_svc` with a principal role, a catalog role holding `CATALOG_MANAGE_CONTENT`, and the namespace `shop`. Flink authenticates with the OAuth2 client credentials of `flink_svc`, never with root. The credentials are written to the gitignored `output/flink_svc.env`. RustFS cannot vend credentials, so Flink holds static S3 keys.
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

### make up
* First to run colima if running with compose:
  ```sh
  colima start simplest
  # then build flink image and run 
  RUNTIME=compose make up
  ```

  Trace:
  ```sh
  ...
  Container object-store Started
  Container jobmanager Started
  Container taskmanager Started
  Container object-store Healthy
  Container create-bucket Started
  Container polaris Started
  ```

* When running with Apple container
  ```sh
  make up
  ```

### make setup

* Output
```
python3 lab.py setup
catalog shop_catalog: created
principal flink_svc: created
roles: flink_svc -> flink_role -> flink_catalog_role with CATALOG_MANAGE_CONTENT on shop_catalog
namespace shop: created
wrote output/flink_svc.env
```

* Verify Catalog:
```sh
B=http://localhost:8181
TOKEN=$(curl -s $B/api/catalog/v1/oauth/tokens \
  -d grant_type=client_credentials -d client_id=root -d client_secret=s3cr3t \
  -d scope=PRINCIPAL_ROLE:ALL | jq -r .access_token)
H="Authorization: Bearer $TOKEN"

# management: catalogs, principals
curl -s -H "$H" $B/api/management/v1/catalogs | jq
curl -s -H "$H" $B/api/management/v1/principals | jq

# Iceberg catalog content (catalog = shop_catalog, namespace = shop)
curl -s -H "$H" $B/api/catalog/v1/shop_catalog/namespaces | jq

```

### make ingest

> RECALL that the ddl.src_* are packaged in run1.sql so datagen creates source records in the different streaming tables in 
> flink default_catalog.default_database.

* In Flink admin console 4 applications are completed
* Verify tables created:
```sh
curl -s -H "$H" $B/api/catalog/v1/shop_catalog/namespaces/shop/tables | jq
```

```json
{
  "identifiers": [
    {
      "namespace": [
        "shop"
      ],
      "name": "dim_customers"
    },
    {
      "namespace": [
        "shop"
      ],
      "name": "dim_drivers"
    },
    {
      "namespace": [
        "shop"
      ],
      "name": "fact_rides"
    },
    {
      "namespace": [
        "shop"
      ],
      "name": "dim_enriched_rides"
    }
  ],
  "next-page-token": null
}
```

### make aggregate

This time 2 Flink applications are running:

![](../docs/job2-running.png)

### How to validate

`make validate` renders the sources with a very high `RATE` so the batch reads do not wait, then runs `tests/validate.sql` in batch mode. It retries until the aggregate jobs have caught up. It prints `chk | expected | actual | status` and requires all 11 to PASS:

| Check | Meaning |
| --- | --- |
| `fact_rides_rows`, `enriched_rides_rows` | `ROWS` rows each: no ride lost by the write or the join |
| `dim_customers_rows`, `dim_drivers_rows` | one row per key |
| `fare_cents_*_vs_source` (4) | total fare in cents equals the source total in the fact, the enriched table and both aggregates |
| `agg_driver_rows_unique_rides`, `agg_customer_rows_unique_rides` | one row per key, per-key ride counts add up to `ROWS` |
| `fact_rides_snapshots_gt_1` | the `$snapshots` metadata table shows several commits |

Then it reads `fact_rides` at its first snapshot (time travel: some rides, not all), asks Polaris through the REST API for the six tables of `shop` and lists the bucket for Parquet and metadata files. It ends with `VALID`.

```sh
attempt 1: 11 PASS, 0 FAIL
|fact_rides_rows|10000|10000|PASS|
|enriched_rides_rows|10000|10000|PASS|
|dim_customers_rows|500|500|PASS|
|dim_drivers_rows|100|100|PASS|
|fare_cents_fact_vs_source|42487500|42487500|PASS|
|fare_cents_enriched_vs_source|42487500|42487500|PASS|
|fare_cents_agg_driver_vs_so...|42487500|42487500|PASS|
|fare_cents_agg_customer_vs_...|42487500|42487500|PASS|
|agg_driver_rows_unique_rides|10000|10000|PASS|
|agg_customer_rows_unique_rides|10000|10000|PASS|
|fact_rides_snapshots_gt_1|2|6|PASS|

PASS time travel to snapshot 6842841833775534746
python3 lab.py check
PASS polaris lists 6/6 tables
PASS bucket holds 25 parquet files and 25 metadata files
python3 lab.py cancel-running
VALID

```

### make sql

In the Flink sql client:

```sql
show catalogs;
use  catalog polaris;
show databases;
use shop;
show tables;

+--------------------+
|         table name |
+--------------------+
| agg_customer_stats |
|   agg_driver_stats |
|      dim_customers |
|        dim_drivers |
| dim_enriched_rides |
|         fact_rides |
+--------------------+

select * from fact_rides;q
select * from agg_customer_stats;
select * from agg_driver_stats;
```

## User story coverage

Tracks the user stories of [issue 5](https://github.com/jbcodeforce/flink-studies/issues/5). Run every command from `code/iceberg/oss-flink`. A full run is `make reset up setup ingest wait-ingest aggregate validate`; it ends with `VALID` when the stories marked **validate** hold.

| # | Story | Status | How it is supported | Command that validates it |
| --- | --- | --- | --- | --- |
| 1 | Docker Compose on Linux and Windows | Supported | `docker-compose.yaml`, the reference topology. Verified on Compose over a Colima VM, not on native Linux or Windows | `RUNTIME=compose make up` then `curl -sf localhost:8081/overview && curl -sf localhost:8182/q/health/ready` |
| 2 | Apple `container` CLI on macOS | Supported | `start-containers.sh`, a hand translation of the Compose file | `RUNTIME=container make up` then the same two `curl` calls |
| 3 | `make up` picks the runtime, `RUNTIME=` overrides | Supported | `RUNTIME ?=` in the `Makefile`: `container` on macOS when the CLI exists, else `compose` | `make -n up` and `RUNTIME=compose make -n up` show which runtime is chosen |
| 4 | `make down` and `make reset` remove everything | Supported | `down` removes containers (and volumes on Compose), `clean` deletes `output/` | `make reset && docker ps -a && ls output` (no Study container, no `output/`) |
| 5 | `make setup` creates catalog, namespace, principal, roles, grants | Supported | `lab.py setup` calls the Polaris management API | `make setup`,  curl -s -H "$H" $B/api/catalog/v1/shop_catalog/namespaces | jq |
| 6 | Flink authenticates as `flink_svc`, not root | Supported | OAuth2 client credentials from `output/flink_svc.env` are rendered into `init_session.sql` | `grep -n FLINK_CLIENT init_session.sql` shows the template uses the `flink_svc` credential; `grep -ci root output/init_session.sql` prints 0 |
| 7 | Credentials in a gitignored `.env`, committed `.env.example` | Supported | `.gitignore` lists `.env` and `output/` | `git check-ignore .env output && git ls-files .env.example` |
| 8 | Datagen sources bounded by `ROWS` and `RATE` | Supported | `ddl.src_customers.sql`, `ddl.src_drivers.sql`, `ddl.src_car_rides.sql` | `make ingest wait-ingest`, then `make validate` (check `fact_rides_rows` equals `ROWS`) |
| 9 | `dim_customers`, `dim_drivers` upsert tables with primary keys | Supported | `PRIMARY KEY ... NOT ENFORCED`, `write.upsert.enabled=true`, format-version 2 | `make validate` (checks `dim_customers_rows`, `dim_drivers_rows`) |
| 10 | `fact_rides` append table | Supported | `ddl.fact_rides.sql`, no primary key, no upsert | `make validate` (checks `fact_rides_rows`, `fare_cents_fact_vs_source`) |
| 11 | `dim_enriched_rides` from a streaming join with state TTL | Supported | `dml.dim_enriched_rides.sql` joins the three sources; `table.exec.state.ttl` is 1 h in `init_session.sql` | `make validate` (checks `enriched_rides_rows`, `fare_cents_enriched_vs_source`) |
| 12 | Aggregates read `dim_enriched_rides` from Iceberg | Supported | `dml.agg_*.sql` use `'streaming'='true'` with `TABLE_SCAN_THEN_INCREMENTAL` | `make aggregate validate` (checks `fare_cents_agg_driver_vs_source`, `fare_cents_agg_customer_vs_source`) |
| 13 | One `ddl.*` / `dml.*` file per table and job, merged per stage | Supported | `render.py` fills placeholders; the `Makefile` concatenates into `run1.sql` and `run2.sql` | `make ingest aggregate && ls output/run1.sql output/run2.sql` |
| 14 | `make ingest` and `make aggregate` are separate stages | Supported | `INGEST` and `AGGREGATE` lists in the `Makefile` | `make ingest wait-ingest`, inspect with `make sql`, then `make aggregate` |
| 15 | `fact_rides` and `dim_enriched_rides` hold exactly `ROWS` rows | Supported | batch count against `ROWS` in `tests/validate.sql` | `make validate` (checks `fact_rides_rows`, `enriched_rides_rows`) |
| 16 | Total fare equal in fact and both aggregates | Supported | fare in cents compared with the source total in four checks | `make validate` (checks `fare_cents_*_vs_source`) |
| 17 | No duplicate keys, more than one snapshot per table | Partial | Key uniqueness is shown by dimension row counts equal to the key count and by aggregate ride counts summing to `ROWS`. The snapshot check covers `fact_rides` only | `make validate` (checks `dim_*_rows`, `agg_*_rows_unique_rides`, `fact_rides_snapshots_gt_1`) |
| 18 | Time travel and a Polaris REST listing | Supported | `tests/time_travel.sql` reads the first snapshot; `lab.py check` lists tables and bucket files | `make validate` (prints `PASS time travel to snapshot <id>`, then the Polaris and bucket checks) |
| 19 | `make validate` waits for the aggregates, then cancels them | Supported | retry loop of up to `ATTEMPTS` (12) runs, then `lab.py cancel-running` | `make validate` prints `attempt N: 11 PASS, 0 FAIL`, ends with `VALID`; the Flink UI shows no running job |
| 20 | README states Goal, Status, Implementation approach, How to run, How to validate, limitations | Supported | [README.md](./README.md) | `grep -E '^## (Goal|Status|Implementation approach|How to run|How to validate)' README.md` |
| 21 | `demo_mgr_cli.py check code/iceberg` exits 0 | Supported | layout rules in `tools/flink_layout.py` | from the repository root: `uv run --project tools tools/demo_mgr_cli.py check code/iceberg` |
| 22 | `docs/techno/iceberg.md` links to the Study | Supported | link to `code/iceberg/oss-flink` in the Book page | `grep -n 'code/iceberg' docs/techno/iceberg.md` (from the repository root) |

Gap: story 17 asks for more than one snapshot per table, but `tests/validate.sql` checks `fact_rides` only.
