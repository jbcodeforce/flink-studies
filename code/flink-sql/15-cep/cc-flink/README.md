# Complex Event Processing on Confluent Cloud (dbt)

## Goal

Detect the pattern "temperature above 51, then below 51, then above 51" per sensor with `MATCH_RECOGNIZE`, deployed as a dbt streaming model on Confluent Cloud.

## Status

WIP. Requires a Confluent Cloud environment with a Flink compute pool and the `dbt-confluent` adapter. `deploy_manifest.json` lists the dbt-managed statement with the `_noop` placeholder file, and there is no DDL or data for the source table `temperature_readings`: it must already exist. Not deployed since the move to `cc-flink/`.

## Implementation approach

- dbt project `cep` ([dbt_project.yml](dbt_project.yml), profile `cc_flink`).
- `models/three-events/temp_chg.sql`: materialization `streaming_table`, append changelog, Avro Schema Registry value format, `earliest-offset` startup. It reads `temperature_readings`, partitions by `sensor_id`, orders by `ts`, and uses `PATTERN (A B C)` with `A > 51`, `B < 51`, `C > 51`, `ONE ROW PER MATCH`.
- `models/three-events/temp_chg_model.yml` and `sl_dbt.yaml` declare the output columns.
- The open source SQL client variant is under `../oss/` (being renamed to `oss-flink`).

## How to run

Prerequisites: a dbt profile `cc_flink` (see the `dbt` skill and `deployment/` for the profile and credentials in `~/.confluent/.env`), and a `temperature_readings` table with `sensor_id`, `temperature` and `ts`.

```sh
cd code/flink-sql/15-cep/cc-flink
dbt run --select temp_chg
```

## How to validate

Insert a sequence for one sensor, for example 52, 50, 53 in time order, then:

```sql
SELECT * FROM temp_chg;
```

One row with `first_temp = 52`, `middle_temp = 50`, `last_temp = 53` must appear. A sequence that never drops below 51 must produce no row. Event-time matching needs the watermark to advance, so keep sending events after the last one of the pattern.
