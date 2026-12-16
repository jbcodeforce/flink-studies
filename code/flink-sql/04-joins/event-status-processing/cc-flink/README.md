# Event Status Table on Confluent Cloud

## Goal

Create the `event_status` CDC table used to detect `eventProcessed` transitions from false to true.

## Status

WIP. Early stage: only the DDL exists and it does not deploy as written. `ddl.event_status.sql` lacks the leading `CREATE TABLE event_status (` line, has no comma between `value.format` and `key.format`, and ends with a stray `...);`. There is no pipeline SQL yet.

## Implementation approach

- `ddl.event_status.sql`: columns `group_uid`, `eventId`, `eventProcessed`, `event_timestamp`; primary key `eventId`; append changelog, Avro Schema Registry key and value, one bucket.
- `deploy_manifest.json` has a single `ddl` group (statement name `esp-ddl-event-status`). Deployed through the shared tools.
- Planned: self-join on `eventId` or aggregation, see [../README.md](../README.md).

## How to run

Credentials and environment IDs come from `~/.confluent/.env`.

```sh
cd code/flink-sql/04-joins/event-status-processing/cc-flink

make sync
make deploy-ddl
make drop-tables
```

## How to validate

After fixing the DDL, `SHOW CREATE TABLE event_status;` must show the table with primary key `eventId`. No data validation is possible until pipeline SQL and seed data are added.
