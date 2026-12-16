# Confluent Cloud: Self Joins on Music Streaming Events

## Goal

Demonstrate generic event envelopes (subscription and deviceSwap), reference-table joins to resolve `party_id`, expansion to all accounts in a party, and a self-join on `event_stream` to attach sibling subscription details.

## Status

Ready. Requires a Confluent Cloud environment with a Flink compute pool and Schema Registry. Not re-deployed since the study layout migration; the Makefile is still the legacy one that delegates to `../../../tools`.

## Implementation approach

- DDL: `ddl.party_info.sql` (upsert reference table), `ddl.event_stream.sql` (envelope with `context_data` and `event_details ARRAY<STRING>`), `ddl.enriched_party_events.sql` (sink).
- Data: `dml.insert_party_info.sql`, `dml.insert_event_stream.sql`; alternatively the Python producers in [../python](../python/), whose Avro schemas in `../python/schemas/` match the DDL.
- `dml.enrich_party_subscriptions.sql`: joins to resolve `party_id`, expands to all accounts, and self-joins `event_stream`.
- `deploy_manifest.json` groups `ddl`, `pipeline`, `data`; statement names start with `e042-`. Domain context and architecture are in [../README.md](../README.md).

## How to run

Credentials and environment IDs come from `~/.confluent/.env`.

```sh
cd code/flink-sql/04-joins/self-joins/cc-flink

make sync
make deploy-ddl
make deploy-data      # optional seed via INSERT statements
make deploy-pipeline  # dml.enrich_party_subscriptions.sql
```

Alternative to the INSERT statements:

```sh
cd ../python
uv sync
source ../../set_env.sh
uv run producers/produce_party_info.py
uv run producers/produce_event_stream.py
```

Keys produced: `party_info` uses Avro key `{party_id, account_number}`; `event_stream` uses Avro key `{event_id}`.

Undeploy:

```sh
make undeploy-pipeline
make drop-tables
```

## How to validate

```sql
-- Raw envelope stream
SELECT * FROM event_stream LIMIT 10;

-- Reference table (upsert, infinite retention)
SELECT * FROM party_info ORDER BY party_id, account_number;

-- Enriched output: deviceSwap on acc-002 with sibling subscription on acc-001
SELECT * FROM enriched_party_events
WHERE event_type = 'deviceSwap'
ORDER BY event_time;
```

The last query must return the `deviceSwap` event of `acc-002` carrying the subscription details of the sibling account `acc-001`.
