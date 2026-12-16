# Group Hierarchy Flattening on Confluent Cloud

## Goal

Flatten a group and sub-group hierarchy into persons per group with self-joins and `ARRAY_AGG`, and apply tombstone-aware soft deletion of group members.

## Status

Ready. Requires a Confluent Cloud environment with a Flink compute pool. Not re-deployed since the study layout migration.

## Implementation approach

- DDL: `ddl.group_hierarchy.sql`, `ddl.groups_users_rec.sql`, `ddl.dim_latest_group_users_rec.sql`.
- Data: `insert_group_hierarchy.sql`, `insert_groups_users_rec.sql`.
- Pipeline: `dml.group_hierarchy.sql` (direct members), `dml.2nd_level_hierarchy.sql` (sub-group flattening with `UNION ALL`), `dml.dim_latest_group_users.sql` (left join on the latest tombstone timestamp to set `is_deleted`).
- `deploy_manifest.json` groups `ddl`, `data`, `pipeline`; statement names start with `gu-`. Deployed through the shared tools.

## How to run

Credentials and environment IDs come from `~/.confluent/.env`.

```sh
cd code/flink-sql/04-joins/group-users/cc-flink

make sync
make deploy           # ddl -> data -> pipeline
make undeploy
make drop-tables
```

## How to validate

```sql
SELECT * FROM group_hierarchy;
SELECT * FROM dim_latest_group_users_rec;
```

Parent groups must list the persons of their sub-groups (see [../docs/person_dep_flat.png](../docs/person_dep_flat.png) and [../docs/2nd_lvl_groups.png](../docs/2nd_lvl_groups.png)). Members covered by a later tombstone must have `is_deleted = TRUE`, unless a newer event re-instated them.
