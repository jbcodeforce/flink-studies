# Frankenstein Rows on Confluent Cloud

## Goal

Show that `ROW_NUMBER()` followed by `GROUP BY ... MAX()` can emit rows blended from different source rows, and that a direct projection is safe.

## Status

Experimental. Requires a Confluent Cloud environment with a Flink compute pool. The numbered files are meant to be read in order.

## Implementation approach

`00` to `02` create the source and the buggy and safe sinks. `05_proof_v3_retract_frankenstein.sql` seeds events that include a timestamp tie. `06_dml_buggy.sql` and `07_dml_safe.sql` are the two continuous queries. `08_verify.sql` is a manual check and is not part of the manifest. Statement names start with `cc-flink-frank-`.

## How to run

```sh
source ../../../../set_env.sh   # Confluent Cloud credentials
make sync
make deploy-ddl
make deploy-pipeline             # buggy and safe queries
make deploy-data                 # seed events with a tie
```

Teardown: `make undeploy && make drop-tables`.

## How to validate

Run `08_verify.sql` in the workspace right after seeding, before log compaction. Any row from the buggy sink that has no matching source event is a Frankenstein row. The safe sink returns none. Details in [../README.md](../README.md).
