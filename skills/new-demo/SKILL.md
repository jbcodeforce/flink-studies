---
name: new-demo
description: Create a new End-to-end demo under e2e-demos/ with working Flink SQL, producers, deploy manifest and the standard layout. Use when adding a customer-facing, multi-component demonstration that solves a business problem, or when jump-starting or scaffolding a streaming demo.
---

# New End-to-end demo

Layout rules: [AGENTS.md](../../AGENTS.md). Deep reference: [tools/jump_start/reference/](../../tools/jump_start/reference/) (`confluent-flink-sql.md`, `local-docker.md`, `use-case-templates.md` for presets).

## Steps

1. Ask for the business problem and domain, the key entities and Kafka topics, the Flavors (`cc-flink`, `oss-flink`, `cp-flink`), the demo name, and the success criteria (validation queries, expected output).
2. Scaffold working content in one command (no LLM needed):

   ```bash
   uv run --project tools jump-start init --name <slug> --domain <domain> \
     --targets cc-flink,oss-flink --topics topic-a,topic-b --output e2e-demos/<slug>
   ```

   Output: root `README.md`, `cc-flink/` (`ddl.*.sql`, `dml.pipeline.sql`, `Makefile`, `deploy_manifest.json`, `IaC/`), `oss-flink/` (compose, `scripts/run_demo.sh`), `python/producers/`. For interactive design use `uv run --project tools jump-start-agent`.
3. Replace the sample SQL with the business logic. Then regenerate the manifest (never hand-author statement names; prefix them with a short per-demo prefix such as `e071-`, they must be unique repository-wide):

   ```bash
   uv run --project tools jump-start manifest --path e2e-demos/<slug>/cc-flink
   ```

4. If `cc-flink` needs Terraform, fill `cc-flink/IaC/` (two phases: apply IaC, then application steps); delete it otherwise. `cp-flink` is a stub: keep it only if the demo supports it.
5. Add the demo to the index in `e2e-demos/README.md`.
6. Complete each Flavor README: **Goal**, **Status**, **Implementation approach**, **How to run**, **How to validate** (test queries and expected results).
7. Validate: `uv run --project tools jump-start validate --path e2e-demos/<slug>`, then run `check-layout`. Done when both exit 0 and no `TODO` remains.

## Confluent Cloud Flink SQL rules

Never use `'connector' = 'kafka'`, `'topic'`, `'bootstrap.servers'`. On every table:

```sql
'key.format' = 'avro-registry',
'value.format' = 'avro-registry',
'kafka.consumer.isolation-level' = 'read-uncommitted'
```

Key column first in the schema; `DISTRIBUTED BY (key) INTO N BUCKETS` or `PRIMARY KEY (...) NOT ENFORCED`. File names: `ddl.<table>.sql`, `dml.<name>.sql`, `tests/` for insert and validation SQL.
