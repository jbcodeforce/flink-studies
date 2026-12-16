# Confluent Cloud: Raw Value to Multiple Event Types

## Goal

Read multi-schema JSON (Confluent wire format) from `raw_account_events` through the Flink `raw-value` metadata, strip the 5-byte prefix, parse with `JSON_VALUE`, and write the Avro-union `account_events` sink (same shape as 07-1).

Source producers register three incompatible JSON schemas as versions of `raw_account_events-value` (TopicNameStrategy, compatibility NONE) and pin `use.schema.id` per event type.

## Status

Ready. Requires a Confluent Cloud environment with a Flink compute pool and Schema Registry. Not re-deployed since the study layout migration. The Makefile is still the legacy one that delegates to `../../tools`, and the folder holds a stray `dml.raw_to_account_events copy.sql` that the manifest does not use.

## Implementation approach

- `ddl.raw_account_events.sql`: source table exposing the raw value bytes.
- `ddl.account_events.sql`: Avro-union sink, as in 07-1.
- `dml.raw_to_account_events.sql`: the transform (substring after the wire-format prefix, `JSON_VALUE`).
- `deploy_manifest.json` groups `ddl` and `pipeline`; statement names start with `e072-`.
- Producers, consumers and `cleanup_schema_registry.py` are in [../python](../python/); schemas in `../schemas/`. Schema Registry subject details are in [../README.md](../README.md).

## How to run

Credentials and environment IDs come from `~/.confluent/.env`.

```sh
cd code/flink-sql/07-2-raw-to-multiple-types/cc-flink

make sync
make deploy-ddl
make deploy-pipeline
```

Redeploy the transform after DML changes:

```sh
make undeploy-pipeline
make deploy-pipeline
```

Produce and consume test data:

```sh
cd ../python
uv sync
source ../../set_env.sh
uv run producers/produce_raw_account_events.py
uv run consumers/consume_raw_account_events.py --from-beginning --max-messages 3
```

Undeploy and clean the topic and Schema Registry subjects:

```sh
make undeploy-pipeline
make drop-tables
cd ../python
uv run cleanup_schema_registry.py
uv run cleanup_schema_registry.py --include-sink   # optional: account_events topic and subjects
```

## How to validate

The consumer output must show three distinct `schema_id` values, one per event type. Then in Flink:

```sql
-- JSON after wire-format prefix (magic + schema_id)
SELECT SUBSTRING(CAST(`val` AS STRING), 6) AS payload
FROM raw_account_events
LIMIT 10;

SELECT * FROM account_events WHERE eventDetail.DeviceSwapDetail IS NOT NULL;
SELECT * FROM account_events WHERE eventDetail.SubscriptionDetail IS NOT NULL;
SELECT * FROM account_events WHERE eventDetail.DeviceCloseDetail IS NOT NULL;
```

Each `account_events` query must return only events of its own type. See [../docs/sink-table-content.png](../docs/sink-table-content.png).
