# Many-to-Many Pairing on Confluent Cloud

## Goal

Compare three ways to pair users and tasks of the same project on Confluent Cloud: a plain join (all combinations), `ROW_NUMBER` top-1 (one updating row per project) and `MATCH_RECOGNIZE` (sequential pairs, append only).

## Status

WIP. Requires a Confluent Cloud environment with a Flink compute pool. Not yet run against a live cluster; the SQL is checked for syntax and semantics only. The open source variant is documented in [../README.md](../README.md).

## Implementation approach

- `ddl.project_events.sql` creates `project_events` with an event-time watermark; `dml.insert_project_events.sql` loads users `u1`, `u2`, tasks `t1` to `t3` and trailing `FLUSH` events that advance the watermark.
- `dml.cartesian_join.sql`: regular inner join, 6 combinations for project `P`.
- `dml.rownumber_top1.sql`: top-1 by `event_ts DESC`, produces `-U` and `+U` pairs.
- `dml.match_recognize.sql`: `PATTERN (U T+ NEXTU)`, preceded by `SET 'sql.tables.scan.idle-timeout' = '1 s'`.
- `deploy_manifest.json` groups `ddl`, `data`, `pipeline` (only `match_recognize`); statement names start with `m2m-`. `deploy_all` runs `ddl` and `data`; the three queries are foreground SELECTs run in a Workspace.

## How to run

Credentials and environment IDs come from `~/.confluent/.env`.

```sh
cd code/flink-sql/04-joins/many-to-many-pairing/cc-flink

make sync
make deploy             # ddl + data
make deploy-pipeline    # optional: the MATCH_RECOGNIZE statement
make drop-tables
```

Then paste each `dml.*.sql` query in a Workspace session (keep the `SET` of `dml.match_recognize.sql` in the same session).

## How to validate

Compare each query output with the result tables in [../README.md](../README.md): the cartesian join gives 6 `+I` rows for `P` plus `(Q,u9,t9)`; top-1 shows `-U`/`+U` ending on `t3`; `MATCH_RECOGNIZE` gives `(P,u1,t1)`, `(P,u2,t2)` and `(Q,u9,t9)`, with `t3` dropped.
