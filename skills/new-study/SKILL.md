---
name: new-study
description: Create a new Study under code/flink-sql/ (or another Study folder) with the standard layout. Use when adding a Flink SQL, Table API or DataStream topic example, tutorial or exercise.
---

# New Study

A Study teaches one topic. Content that needs its own infrastructure as code is an End-to-end demo: use `new-demo`.

1. Ask the user for the topic, the Flavors to support (`oss-flink`, `cp-flink`, `cc-flink`; `cc-dbt` is a Variant) and the folder number. Take the next free `NN-` under `code/flink-sql/` (`ls code/flink-sql`).
2. Several patterns on one topic make a Group folder: create one Study per pattern inside it, plus an index README.
3. Generate the Skeleton: `uv run --project tools tools/demo_mgr_cli.py new study <path> --flavor <flavor> [--flavor ...]`.
4. Replace every `TODO` in the generated READMEs. Put data and producers used by several Flavors in `data/` and `producers/` at the Study root.
5. Run `check-layout` on the Study. Done when it exits 0 and no `TODO` remains.
