# Sensor Rule Matching on Confluent Cloud

## Goal

Enrich sensor readings with the per-tenant threshold rule active at reading time, using a temporal join on `sensor_rules`.

## Status

WIP, not deployable. `deploy_manifest.json` references `ddl.sensors.sql`, `ddl.sensor_rules.sql`, `dml.insert_sensor_rules.sql` and `dml.rule_match.sql`, none of which exist. The SQL stubs are only in [../README.md](../README.md).

## Implementation approach

Planned files, taken from the manifest (statement names start with `rms-`):

- `ddl.sensors.sql`: `sensors` source (Faker connector for testing); `ddl.sensor_rules.sql`: versioned rules keyed `(tenant_id, rule_id, parameter_id)`.
- `dml.insert_sensor_rules.sql`: seed thresholds.
- `dml.rule_match.sql`: `LEFT JOIN sensor_rules FOR SYSTEM TIME AS OF s.created_at`, with a `BELOW`, `ABOVE` or `OK` status.

## How to run

After the four files are added (credentials and environment IDs come from `~/.confluent/.env`):

```sh
cd code/flink-sql/04-joins/rule-match-on-sensors/cc-flink

make sync
make deploy           # ddl -> data -> pipeline
make undeploy
make drop-tables
```

## How to validate

Run the rule-match query and check that readings below `low_threshold` show `BELOW`, readings above `high_threshold` show `ABOVE`, and a reading with no rule keeps NULL thresholds (left join). Nothing can be validated until the missing files exist.
