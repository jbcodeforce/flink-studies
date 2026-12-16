# Data Skew and Salted Join on Confluent Cloud

## Goal

Compare a plain join on a skewed key with a salted join that spreads the hot key over several subtasks.

## Status

WIP. Requires a Confluent Cloud environment with a Flink compute pool. `insert_users.sql` and `insert_groups.sql` create `src_users` and `src_groups` themselves, but the manifest `drop_tables` lists `users` and `groups` instead. `dml.salted_joins.sql` reads `users_salted` and `groups_salted`, which no file in this folder creates, so the salted join cannot deploy as is.

## Implementation approach

- `insert_groups.sql` creates `src_groups` and seeds it with one very large group to create skew; `insert_users.sql` creates and seeds `src_users`.
- `dml.joins_user_group.sql`: baseline join of `src_users` and `src_groups` on `group_id`.
- `dml.salted_joins.sql`: CTAS `grouped_user` joining `users_salted` and `groups_salted` on `(group_id, salt_id)`, keyed `(id, group_id, salt_id)`, 3 buckets.
- `deploy_manifest.json` groups `data` and `pipeline`; statement names start with `ds-`. Deployed through the shared tools.

## How to run

Credentials and environment IDs come from `~/.confluent/.env`.

```sh
cd code/flink-sql/04-joins/data-skew/cc-flink

make sync
make deploy-data
make deploy-pipeline    # skewed join and salted join side by side
make undeploy
make drop-tables
```

## How to validate

Open the statement details in the Confluent Cloud UI and compare per-operator throughput and back-pressure: the baseline join concentrates load on one subtask, the salted join distributes it. `SELECT * FROM grouped_user LIMIT 10;` must return rows with `salt_id` between 0 and N-1 and the same `group_name` values as the baseline join.
