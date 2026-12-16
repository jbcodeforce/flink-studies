# Null Propagation on Confluent Cloud

## Goal

Show that Flink propagates a NULL column (`testresults`) from a raw JSON topic to a sink table when records are written with SQL `INSERT`.

## Status

Ready. Requires a Confluent Cloud environment with a Flink compute pool and Schema Registry. Not re-deployed since the move to `cc-flink/`.

## Implementation approach

- `ddl.raw_tickets.sql` creates the source topic and table `raw_tickets` (JSON Schema Registry format).
- `ddl.src_tickets.sql` creates the upsert sink `src_tickets` (primary key `case_id`, `json-registry`).
- `dml.src_tickets.sql` is the pipeline: it converts `creation_ts` with `TO_TIMESTAMP_LTZ`, keeps `$rowtime` as `first_ts`, and selects every column, NULLs included.
- `insert.raw_tickets.sql` seeds 10 tickets, several with NULL `description`, `priority`, `owner` or `testresults`.
- `deploy_manifest.json` groups: `ddl`, `pipeline`, `data`; statement names start with `cc-flink-`. Deployed through `tools.mk`.
- The Python producer for the "missing column" case lives in [../python](../python/), outside this Flavor.

## How to run

Credentials and environment IDs are read from `~/.confluent/.env`.

```sh
cd code/flink-sql/01-process-null/cc-flink

make sync       # once, install tool dependencies
make deploy     # ddl -> pipeline -> data
make undeploy   # stop data and pipeline statements
make drop-tables
```

## How to validate

```sql
SELECT case_id, testresults, priority, owner FROM src_tickets;
```

`case_002`, `case_004` and `case_008` must show `testresults = NULL`; `case_003` and `case_005` must show `priority = NULL`; `case_005` and `case_007` must show `owner = NULL`. The NULLs seeded in `raw_tickets` reach `src_tickets` unchanged. Expected screenshot: [../docs/null_propagated.png](../docs/null_propagated.png). See [../README.md](../README.md) for the producer-based test of an omitted column.
