# Confluent Cloud: Multiple Event Types

## Goal

Demonstrate an Avro union `eventDetail` (DeviceSwap, Subscription, DeviceClose) on topic `account_events` and filter each branch in Flink SQL.

## Status

Ready. Requires a Confluent Cloud environment with a Flink compute pool and Schema Registry. Not re-deployed since the study layout migration; the `Makefile` is still the legacy one that delegates to `../../tools` instead of including `tools.mk`.

## Implementation approach

- `ddl.account_events.sql` creates the `account_events` table with the union-typed `eventDetail`.
- `dml.insert_account_events.sql` inserts one event of each type.
- Alternative data source: the Python producer in [../python](../python/) writes the same events with the Avro schemas in `../python/schemas/`.
- `deploy_manifest.json` groups `ddl` and `data`; statement names start with `e071-`. Schema details are in [../README.md](../README.md).

## How to run

Credentials and environment IDs come from `~/.confluent/.env`.

```sh
cd code/flink-sql/07-1-multiple-event-types/cc-flink

make sync
make deploy-ddl
make deploy-data
```

Alternative to the INSERT statements:

```sh
cd ../python
uv sync
source ../../set_env.sh
uv run producers/produce_account_events.py
```

Undeploy:

```sh
make undeploy-data
make drop-tables
```

## How to validate

```sql
SHOW CREATE TABLE account_events;

SELECT * FROM account_events
WHERE eventDetail.DeviceSwapDetail IS NOT NULL;

SELECT * FROM account_events
WHERE eventDetail.SubscriptionDetail IS NOT NULL;

SELECT * FROM account_events
WHERE eventDetail.DeviceCloseDetail IS NOT NULL;
```

Each query must return only the events of its own type. Expected output:

![](../docs/071-results.png)
