# PRD — Align `cc-flink` with `oss-flink` logic (classical rehydration)

Status: **Proposed** (not implemented)
Scope: `code/flink-sql/14-rehydration/classical-rehydration/`
Reference implementation: `oss-flink/` (Apache Flink OSS, CSV → Iceberg upsert)
Target implementation: `cc-flink/` (Confluent Cloud Flink SQL, Kafka → Kafka upsert)

---

## 1. Purpose

Verify that the Flink SQL in `cc-flink/` implements the **same logic** as `oss-flink/`,
adapted only where Confluent Cloud requires it (source/sink connectors, topic buckets,
upsert changelog). Where the two diverge in *logic* rather than in *platform*, decide
which is correct and propose a change to converge them.

This PRD **proposes** changes only. It does not implement them.

## 2. Background

Classical rehydration rebuilds current per-key totals from an append-only event log, then
continues incremental processing. Both flavors model the same pipeline:

```
usage_events (append) → dedup by event_id → SUM(usage_count) / MAX(event_ts) → user_usage_summary (upsert, compact)
```

| | `oss-flink` (reference) | `cc-flink` (target) |
|---|---|---|
| Source | filesystem CSV, bounded, `default_catalog` | Kafka topic `usage_events`, unbounded, `earliest-offset` |
| Sink | Iceberg v2 upsert (Hadoop catalog) | Kafka upsert topic, `changelog.mode=upsert`, `cleanup-policy=compact` |
| Runtime | local Flink 2.3 + Hadoop | Confluent Cloud Flink compute pool |

"Rehydration" = replay the full log from the earliest offset so the upsert sink is
rebuilt in place rather than duplicated.

## 3. What already matches (keep as-is)

The core transformation is identical in both flavors and should not change:

- **Dedup**: `ROW_NUMBER() OVER (PARTITION BY event_id ORDER BY event_ts DESC)`, keep
  `row_num = 1`. Both carry the same comment ("DESC keeps the latest copy per `event_id`").
- **Aggregate**: `SUM(usage_count) AS total_usage`, `MAX(event_ts) AS last_event_time`.
- **Upsert key**: `PRIMARY KEY (user_id, product_id, feature_id) NOT ENFORCED`, and the
  sink `DISTRIBUTED BY` matches that key so one aggregate row maps to one partition.
- **Rehydration trigger**: `scan.startup.mode = 'earliest-offset'` on the source.

For the committed test data (`data/usage_events.csv`, `data/usage_events_replay.csv`) the
two flavors produce **identical** output, because no key is `NULL` and no key is the
literal string `UNKNOWN`. The divergences below only manifest on those edge inputs.

## 4. Findings — where the two diverge

### 4.1 COALESCE placement (semantic difference — the one that matters)

The two files place `COALESCE(..., 'UNKNOWN')` on opposite sides of the `GROUP BY`:

- **`oss-flink`**: COALESCE runs **before** the `GROUP BY`, inside the `deduped_events`
  CTE. The grouping key *is* the sink primary key.
- **`cc-flink`**: COALESCE runs **after** the `GROUP BY`, in the outer `SELECT`. The
  grouping is on the raw `key`; the COALESCE is applied to the already-grouped result.

This is not cosmetic. The two group on different columns:

- `oss-flink` groups on `COALESCE(key, 'UNKNOWN')`. A `NULL` key and a literal
  `'UNKNOWN'` key are merged into **one** group **before** aggregation.
- `cc-flink` groups on the raw `key`. A `NULL` key and a literal `'UNKNOWN'` key form
  **two separate** groups. Both then emit `user_id = 'UNKNOWN'` into the upsert sink,
  which has the same primary key — a **key collision** resolved non-deterministically.

Concrete example. Input rows `A = (key=NULL, p1, f1, usage=5, ts=10:00)` and
`B = (key='UNKNOWN', p1, f1, usage=3, ts=11:00)`:

| | `oss-flink` | `cc-flink` |
|---|---|---|
| Groups | one group (`'UNKNOWN'`, p1, f1) | two groups (`NULL`≠`'UNKNOWN'`) |
| Emitted rows | one row, `total_usage = 8` | two rows, `total_usage = 5` and `3` |
| Upsert result | `8` | last write wins between `5` and `3` |

The `oss-flink` README states the placement is deliberate: *"The COALESCE sits before the
GROUP BY (unlike cc-flink) so the grouping keys are the sink primary key: the Flink 2.3
planner rejects an upsert sink whose primary key is hidden behind an expression."*

**Assessment**: the `oss-flink` placement is the correct one. The `cc-flink` placement is
a latent correctness bug that the default test data happens to mask.

### 4.2 `CAST` vs `TRY_CAST` for `event_ts`

- **`oss-flink`**: `event_ts AS TRY_CAST(event_time AS TIMESTAMP_LTZ(3))` — an unparseable
  `event_time` yields `NULL`; the job keeps running.
- **`cc-flink`**: `event_ts AS CAST(event_time AS TIMESTAMP_LTZ(3))` — an unparseable
  `event_time` fails the job.

`classical-rehydration/oss-flink` is currently the **only** file in the repo that uses
`TRY_CAST`; every other flavor (including `historical-fresh-mix/oss-flink` and all
`cc-flink` sources) uses `CAST`. So `cc-flink` is consistent with the repo-wide
convention, and `oss-flink` is the exception. The producer emits
`yyyy-MM-dd HH:mm:ss.SSS`, which both parse, so the difference is latent.

### 4.3 NULL / bad-row filter

- **`oss-flink`**: `WHERE usage_count IS NOT NULL AND event_ts IS NOT NULL` in the dedup
  subquery, to drop the CSV header row and any unparseable row.
- **`cc-flink`**: no `WHERE`. With `value.format = 'json-registry'` and a typed schema,
  `usage_count` is always a valid `BIGINT`, and `CAST` (not `TRY_CAST`) means `event_ts`
  can never be `NULL` — the job would fail instead. So there is nothing to filter.

This divergence is **expected**: the header-row problem is a CSV artifact that does not
exist for a Kafka topic. It only becomes relevant if `cc-flink` adopts `TRY_CAST` (§4.2).

### 4.4 WATERMARK (declared but unused)

- **`oss-flink`**: no watermark — *"nothing here is event-time based."*
- **`cc-flink`**: `WATERMARK FOR event_ts AS event_ts - INTERVAL '5' SECOND`.

This pipeline has **no event-time operation** — no window, no temporal join, no time-based
`ORDER BY` that consumes the watermark. `ROW_NUMBER ... ORDER BY event_ts` and
`MAX(event_ts)` order/aggregate by the column's *value*, not by event time. The watermark
is therefore **dead code**: removing it does not change the result. Note that most
`cc-flink` sources in the repo do declare a watermark, so this is a convention choice,
not a bug.

## 5. Proposed changes

Ordered by impact. Each is independent; §5.1 is the only one that changes behavior.

### 5.1 Move COALESCE before the GROUP BY (required — correctness)

Restructure `cc-flink/dml.rehydrate_usage.sql` so the COALESCE lives inside the
`deduped_events` CTE, before the `GROUP BY`, mirroring `oss-flink`:

```sql
WITH deduped_events AS (
    SELECT
        coalesce(key, 'UNKNOWN') AS user_id,
        coalesce(product_id, 'UNKNOWN') AS product_id,
        coalesce(feature_id, 'UNKNOWN') AS feature_id,
        usage_count,
        event_ts
    FROM (
        SELECT *, ROW_NUMBER() OVER (PARTITION BY event_id ORDER BY event_ts DESC) AS row_num
        FROM usage_events
    )
    WHERE row_num = 1
)
SELECT user_id, product_id, feature_id,
       SUM(usage_count) AS total_usage,
       MAX(event_ts) AS last_event_time
FROM deduped_events
GROUP BY user_id, product_id, feature_id;
```

Effect: `NULL` and `'UNKNOWN'` keys are merged before aggregation, the grouping key is
exactly the sink primary key, and the upsert-key collision in §4.1 is eliminated.

### 5.2 Decide the `event_ts` cast strategy (recommended — consistency)

Pick one and apply it to **both** flavors so the logic is literally identical:

- **Option A (keep `CAST`, recommended)**: leave `cc-flink` on `CAST` (repo convention)
  and change `oss-flink` to `CAST` as well, dropping its `TRY_CAST` + `WHERE` filter.
  Rationale: the producer always emits a parseable timestamp, so `TRY_CAST` buys nothing
  here and the repo's other 20+ sources all use `CAST`.
- **Option B (adopt `TRY_CAST`)**: switch `cc-flink` to `TRY_CAST` **and** add
  `WHERE usage_count IS NOT NULL AND event_ts IS NOT NULL` to the dedup subquery, so a
  `NULL` `event_ts` is filtered before the `ROW_NUMBER` ordering rather than poisoning it.

Option A is the smaller change and matches the majority convention; Option B matches the
current `oss-flink` file. The PRD recommends **Option A** but leaves the call open (§8).

### 5.3 Remove the unused WATERMARK (optional — clarity)

Delete the `WATERMARK FOR event_ts ...` line from `cc-flink/ddl.usage_events.sql` so the
source DDL matches `oss-flink`'s "no watermark, nothing is event-time based" stance.
Alternatively, keep it and add a one-line comment that it is reserved for future
event-time operations. Removing it has **no** effect on the pipeline result.

### 5.4 Update the docs to match the code (required by "Done means")

- `cc-flink/README.md`: the "json-registry timestamps" section says
  `event_ts AS CAST(...)`; update it if §5.2 changes the cast. Add the expected-results
  table (the 7-row / 8-row output) that `oss-flink/README.md` already carries, so the two
  READMEs state the same contract.
- Root `README.md` "TO DO" already lists a `cp-flink` flavor; clarify that `cc-flink`
  (Confluent **Cloud**) is the supported flavor and `cp-flink` (Confluent **Platform**,
  CMF) is not yet built.

## 6. Out of scope

- The `cp-flink` (Confluent Platform / CMF) flavor listed in the root README TO DO.
- Iceberg small-file compaction (`rewrite_data_files`) noted in the `oss-flink` README.
- Changing the producer scripts or the test data.
- Any change to the dedup/aggregate/upsert **algorithm** — it is already correct and
  identical in both flavors.

## 7. Validation plan

After implementing §5.1–§5.4, confirm parity on Confluent Cloud:

1. Deploy: `make sync && make deploy-ddl && make deploy-pipeline`.
2. Produce the baseline: `uv run produce_usage_events.py --count 30`.
3. Validate: `SELECT * FROM user_usage_summary ORDER BY total_usage DESC;` — one row per
   `(user_id, product_id, feature_id)`, no duplicate keys.
4. **Edge case (new, required by §5.1)**: produce events with a `NULL` key and with the
   literal key `UNKNOWN` for the same `(product_id, feature_id)`, and assert they merge
   into a single summary row with the summed `total_usage` (the old `cc-flink` would
   emit two rows / collide).
5. Replay: produce the duplicate-`event_id` batch (`--with-duplicates`) and confirm totals
   match a full replay of the log (dedup counts each `event_id` once).
6. Teardown: `make undeploy-pipeline && make drop-tables`.

## 8. Open questions

1. **§5.2**: prefer Option A (converge on `CAST`, the repo convention) or Option B
   (converge on `TRY_CAST`, the current `oss-flink` file)?
2. Should the COALESCE-merge edge case (§5.1) be covered by a committed test fixture, or
   is a manual Confluent Cloud run enough?
3. Is the unused WATERMARK (§5.3) worth removing for clarity, or is declaring a watermark
   on every source a deliberate house style to preserve?