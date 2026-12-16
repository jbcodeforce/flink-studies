# Complex Event Processing with the Flink SQL client

## Goal

Detect the pattern "temperature above 51, then below 51, then above 51" per sensor with `MATCH_RECOGNIZE`, using open source Flink and the SQL client.

## Status

WIP, not validated. The DDL files still carry Confluent Cloud table options and use `:` instead of `=` between option key and value (`'changelog.mode': 'append'`), which the SQL parser rejects. They need a `connector` option (Kafka or datagen) and the CC-only options removed before they run on open source Flink.

## Implementation approach

Folder `three-events/`:

- `ddl.temp_chg.sql`: table `temperature_readings` (`sensor_id`, `temperature`, `ts` with watermark on `ts`).
- `dml.temp_chg.sql`: `MATCH_RECOGNIZE` with `PATTERN (A B C)`, `A > 51`, `B < 51`, `C > 51`, `ONE ROW PER MATCH`.
- `tests/ddl.temp_reading.sql`, `tests/insert_temp_reading.sql`: a copy of the table and sample rows (sensor 1 matches, sensor 2 does not).

The Confluent Cloud (dbt) variant is in [../cc-flink](../cc-flink/README.md).

## How to run

Prerequisites: a running Flink cluster and SQL client, see [deployment/](../../../../deployment/).

1. In the SQL client run `three-events/ddl.temp_chg.sql` (after fixing the options, see Status).
2. Run `three-events/tests/insert_temp_reading.sql`.
3. Run `three-events/dml.temp_chg.sql`.

## How to validate

Sensor 1 (53, 49, 54) must produce one row with `first_temp = 53`, `middle_temp = 49`, `last_temp = 54`. Sensor 2 never crosses 51 and produces no row. The watermark must advance past the last event, so insert further rows if no result appears.
