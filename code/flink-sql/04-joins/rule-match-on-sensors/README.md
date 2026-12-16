# Rule Match on Sensors

Apply per-tenant business rules to real-time sensor readings using a **temporal join** on a static rules table (`sensor_rules`). When a sensor reading arrives, Flink looks up the active rule for that tenant and device type as of the reading's timestamp and enriches the record with the applicable thresholds.

> **Status**: WIP, not redeployed since the layout migration. All SQL files are in [cc-flink](./cc-flink/README.md).

## Business Problem

For each device type there is a set of permitted threshold values defined per tenant. When a sensor reading arrives, determine whether it violates the applicable low or high threshold — looking up the rule that was active at the time of the reading.

## Key Concepts

| Concept | Description |
|---------|-------------|
| Temporal join on static table | `LEFT JOIN sensor_rules FOR SYSTEM TIME AS OF s.created_at` — looks up the rule version that was current at the sensor reading's event time |
| Versioned reference table | `sensor_rules` is an upsert/changelog table; Flink uses its event-time history for the point-in-time lookup |
| `PRIMARY KEY(tenant_id, parameter_id)` | One active rule per tenant and device type; an upsert with the same key creates a new version, and the temporal join must match the full primary key |

## Layout

```
cc-flink/   Confluent Cloud Flink SQL (DDL, seed data, rule-match CTAS, deploy manifest)
```

## Prerequisites

1. Confluent Cloud environment with a Flink compute pool
2. Credentials and environment IDs in `~/.confluent/.env`

## Run (Confluent Cloud)

```sh
cd cc-flink

make sync
make deploy-ddl       # create sensors and sensor_rules tables
make deploy-data      # seed sensor_rules with threshold values
make deploy-pipeline  # start the rule-matching join

make undeploy
make drop-tables
```

## Key SQL

Full files are in [cc-flink](./cc-flink/).

### Rules table

[`ddl.sensor_rules.sql`](./cc-flink/ddl.sensor_rules.sql): upsert table with a watermark on `creation_date`. The temporal join must match the full primary key.

```sql
CREATE TABLE sensor_rules (
  tenant_id       STRING NOT NULL,
  parameter_id    BIGINT NOT NULL,   -- acts as device type
  rule_id         BIGINT NOT NULL,
  low_threshold   BIGINT,
  high_threshold  BIGINT,
  creation_date   TIMESTAMP(3),
  PRIMARY KEY(tenant_id, parameter_id) NOT ENFORCED,
  WATERMARK FOR creation_date AS creation_date - INTERVAL '5' SECOND
) DISTRIBUTED BY HASH(tenant_id, parameter_id) INTO 1 BUCKETS WITH (
  'changelog.mode' = 'upsert', ...
);
```

`dml.insert_sensor_rules.sql` seeds five rules; `tenant_b` / parameter 2 gets a second version at 12:00 that replaces the first.

### Sensors source

[`ddl.sensors.sql`](./cc-flink/ddl.sensors.sql): append-only table `sensors` (`tenant_id`, `sensor_id`, `parameter_id`, `measured_value`, `created_at`) with a 5 second watermark. `dml.insert_sensors.sql` inserts five readings, so there is no Faker connector in this version.

### Temporal join

[`dml.rule_match.sql`](./cc-flink/dml.rule_match.sql) creates `sensor_rule_matches` with a CTAS:

```sql
SELECT s.tenant_id, s.sensor_id, s.measured_value, r.low_threshold, r.high_threshold,
  CASE
    WHEN s.measured_value < r.low_threshold  THEN 'BELOW'
    WHEN s.measured_value > r.high_threshold THEN 'ABOVE'
    ELSE 'OK'
  END AS status
FROM sensors s
LEFT JOIN sensor_rules FOR SYSTEM TIME AS OF s.created_at AS r
  ON  s.tenant_id    = r.tenant_id
  AND s.parameter_id = r.parameter_id;
```
