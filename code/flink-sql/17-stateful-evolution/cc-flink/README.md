# Stateful Statement Evolution on Confluent Cloud

## Goal

Run a version 2 of a stateful Flink SQL statement without emitting duplicate historical records to downstream consumers.

## Status

WIP. The three patterns are documented with SQL snippets in [../README.md](../README.md). There is no runnable `ddl.*.sql` / `dml.*.sql` or `deploy_manifest.json` yet.

## Implementation approach

Each pattern starts version 2 from `earliest-offset` to rebuild state, then gates what reaches the sink. The snippets use Confluent Cloud `json-registry` tables.

## How to run

Not runnable yet. Next step: turn each pattern into DDL, DML and a manifest group, then deploy with `make deploy-ddl deploy-pipeline` as in the other `cc-flink` folders.

## How to validate

Not available yet. Count the rows the sink topic receives before and after the cutover timestamp: after cutover there should be no re-emitted historical rows.
