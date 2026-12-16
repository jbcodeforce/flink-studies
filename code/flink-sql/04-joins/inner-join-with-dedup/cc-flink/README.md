# Dedup then Inner Join on Confluent Cloud

## Goal

Deduplicate Asset to AssetType CDC topics with `ROW_NUMBER()`, inner-join them to the type master, and aggregate types and subtypes into arrays per asset.

## Status

Ready. Requires a Confluent Cloud environment with a Flink compute pool. Not re-deployed since the study layout migration.

## Implementation approach

- DDL for four raw tables: `raw_AssetType`, `raw_AssetTypeAsset`, `raw_AssetSubType`, `raw_AssetSubTypeAsset` (watermark on `ts_ltz`).
- `dml.insert_raw_assets.sql` and `dml.insert_raw_sub_assets.sql` insert records including duplicates.
- `dml.inner_join.sql`: dedup CTEs keep the latest row per key (`rn = 1` ordered by `ts_ltz DESC`), then inner join.
- `dml.type_sub_type_array_agg.sql`: adds the left join to subtypes and `ARRAY_AGG(DISTINCT ...)`.
- `deploy_manifest.json` groups `ddl`, `data`, `pipeline`; statement names start with `ijwd-`. Deployed through the shared tools.

## How to run

Credentials and environment IDs come from `~/.confluent/.env`.

```sh
cd code/flink-sql/04-joins/inner-join-with-dedup/cc-flink

make sync
make deploy           # ddl -> data -> pipeline
make undeploy
make drop-tables
```

## How to validate

The two pipeline statements are continuous queries; read their output in the Workspace or in the output topics. Each asset must appear once per latest type, with no duplicate despite duplicated inputs, and assets without a subtype must show NULL or empty subtypes. Compare with [../docs/results.png](../docs/results.png).
