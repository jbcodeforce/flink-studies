# Deploy manifest conventions

Each `cc-flink/` folder should include `deploy_manifest.json` for deployment automation via [`tools.mk`](../../../tools.mk) and [`flink-tools-for-agents`](../../../../flink-tools-for-agents/).

## Generate manifest

From `tools/`:

```bash
uv run --project tools jump-start manifest --path ../e2e-demos/<demo>/cc-flink
```

Or for dbt-confluent projects:

```bash
uv run --project tools jump-start manifest --path ../e2e-demos/<demo>/cc-dbt --dbt
```

Or from `flink-tools-for-agents` directly:

```bash
cd ../flink-tools-for-agents
uv run generate-manifest --sql-dir ../flink-studies/e2e-demos/<demo>/cc-flink
```

## Manifest structure

```json
{
  "user_agent": "flink-studies-<demo>/0.1",
  "deploy_all": ["ddl", "pipeline", "data"],
  "undeploy_all": ["scenario", "data", "pipeline"],
  "drop_tables": ["sink_table", "source_table"],
  "groups": {
    "ddl": [{"name": "<demo>-ddl-entity", "file": "ddl.entity.sql"}],
    "pipeline": [{"name": "<demo>-pipeline", "file": "dml.pipeline.sql"}]
  }
}
```

## Deploy commands

From `cc-flink/` (Makefile delegates to `tools.mk` and `flink-tools-for-agents`):

```bash
make sync
make deploy-ddl
make deploy-pipeline
make undeploy
make drop-tables
```

## Credentials

Set in `~/.confluent/.env`:

| Variable | Purpose |
|----------|---------|
| `FLINK_API_KEY`, `FLINK_API_SECRET` | Flink REST API |
| `ORGANIZATION_ID`, `ENVIRONMENT_ID` | Target org/env |
| `COMPUTE_POOL_ID`, `DB_NAME` | Compute pool and Kafka cluster |
