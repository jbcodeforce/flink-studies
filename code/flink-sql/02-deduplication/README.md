# Deduplication

Group folder: each pattern is its own Study with a `cc-flink/` folder.

| Pattern | Folder | Summary |
|---------|--------|---------|
| Basic deduplication | [basic-dedup/](basic-dedup/) | `ROW_NUMBER()` keeps the latest record per key; tombstones and snapshot query on the result |
| Frankenstein rows | [frankenstein-rows/](frankenstein-rows/) | When dedup followed by `GROUP BY ... MAX()` blends columns from different source rows, and the fix |

## Related

- Rehydration with dedup before aggregation: [14-rehydration](../14-rehydration/README.md)
- Append to upsert and changelog modes: [05-changelog](../05-changelog/README.md)
