# Sensor Rule Matching on Confluent Cloud

## Goal

Enrich sensor readings with the per-tenant threshold rule active at reading time, using a temporal join on `sensor_rules`.

## Status

WIP. Requires a Confluent Cloud environment with a Flink compute pool and Schema Registry. All files named in the manifest exist; not redeployed since the layout migration.

## Implementation approach

Deployed with `deploy_manifest.json` (groups `ddl`, `data`, `pipeline`) through `tools.mk`; statement names start with `rms-`.

- `ddl.sensors.sql`: append-only `sensors` source with a 5 second watermark on `created_at`.
- `ddl.sensor_rules.sql`: upsert `sensor_rules`, `PRIMARY KEY (tenant_id, parameter_id)`, watermark on `creation_date`.
- `dml.insert_sensor_rules.sql`, `dml.insert_sensors.sql`: seed thresholds and readings.
- `dml.rule_match.sql`: CTAS `sensor_rule_matches`, `LEFT JOIN sensor_rules FOR SYSTEM TIME AS OF s.created_at`, with a `BELOW`, `ABOVE` or `OK` status.

## How to run

Credentials and environment IDs come from `~/.confluent/.env`:

```sh
cd code/flink-sql/04-joins/rule-match-on-sensors/cc-flink

make sync
make deploy           # ddl -> data -> pipeline
make undeploy
make drop-tables
```

## How to validate

Run the rule-match query and check that readings below `low_threshold` show `BELOW`, readings above `high_threshold` show `ABOVE`, and a reading with no rule keeps NULL thresholds (left join). The seed data covers the `tenant_b` rule change: the reading at 11:00 uses the first rule version and the one at 13:00 the second.
