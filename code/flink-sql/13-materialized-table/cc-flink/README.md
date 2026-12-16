# Materialized Tables on Confluent Cloud

## Goal

Build a two-step materialized table pipeline on Confluent Cloud: `mt_raw_rides` converts epoch-millisecond ride times into `TIMESTAMP_LTZ` with a watermark, and `dim_car_rides` aggregates rides per driver in 30-minute tumbling windows.

## Status

WIP. Requires a Confluent Cloud environment with a Flink compute pool, and a `raw_rides` topic fed by the producer. `ddl.mt_raw_rides.sql` declares columns as `pickup_ts TO_TIMESTAMP_LTZ(3)`, which is not a valid column type (should be `TIMESTAMP_LTZ(3)`); fix it before the first deploy. `dml.alter_dim-rides.sql` is an `CREATE OR ALTER` evolution step that is not in the manifest.

## Implementation approach

- Source: topic `raw_rides` produced by [../rides_producer.py](../rides_producer.py) (`--schema ride` first, then `--schema ride2` to add `car_type`).
- `ddl.mt_raw_rides.sql`: `CREATE MATERIALIZED TABLE mt_raw_rides` with `FRESHNESS = INTERVAL '1' MINUTE`, watermark on `pickup_ts`, append changelog.
- `dml.dim-car-rides.sql`: `CREATE MATERIALIZED TABLE dim_car_rides`, upsert, Avro, keyed on `(driver_id, window_start, window_end)`.
- `dml.alter_dim-rides.sql`: `CREATE OR ALTER MATERIALIZED TABLE dim_car_rides` with `car_type` and `START_MODE = RESUME_OR_FROM_BEGINNING`, applied manually after the schema evolves.
- `deploy_manifest.json` has one `pipeline` group (statement names start with `mt-`), deployed through `tools.mk`. Dropping tables handles `materialized` entries.

The open source Flink variant is described in [../README.md](../README.md).

## How to run

Credentials and environment IDs come from `~/.confluent/.env`.

```sh
cd code/flink-sql/13-materialized-table
uv run python rides_producer.py --count 200      # fills raw_rides

cd cc-flink
make sync
make deploy          # mt_raw_rides, then dim_car_rides
make undeploy
make drop-tables
```

## How to validate

```sql
SELECT * FROM mt_raw_rides LIMIT 10;
SELECT * FROM dim_car_rides ORDER BY window_start DESC LIMIT 10;
```

`mt_raw_rides` must contain only rows with a non-null `ride_id` and non-null `pickup_ts`. `dim_car_rides` must hold one row per driver and 30-minute window, refreshed about every minute. Screenshots: [../docs/ride.png](../docs/ride.png), [../docs/ride2.png](../docs/ride2.png).
