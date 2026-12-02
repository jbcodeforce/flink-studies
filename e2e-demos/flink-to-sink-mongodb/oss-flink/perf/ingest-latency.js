// Ingest latency + throughput sampler, run by perf.sh inside the mongo container with mongosh.
//
// Parameters (declared by perf.sh before this script is evaluated):
//   DB_NAME     database holding orders_raw
//   DURATION_S  how long to sample
//   POLL_MS     pause between two polls (resolution of the latency measure)
//
// How it works: orders_raw is append-only and each document carries order_ts, the time the datagen
// source emitted the row (UTC). Every poll reads the collection in reverse natural (insertion) order
// until it reaches the newest document of the previous poll. For each new document:
//   latency = time the poll saw the document - order_ts
// so it covers the whole path: source -> Flink -> sink buffer -> MongoDB write -> visible to a reader.
// The result is an upper bound with POLL_MS resolution. It compares clocks of the taskmanager and the
// mongo container, so a clock skew between the two shows up directly in the numbers.

const coll = db.getSiblingDB(DB_NAME).orders_raw;

function pct(sorted, p) {
  if (sorted.length === 0) return null;
  return sorted[Math.min(sorted.length - 1, Math.floor((p / 100) * sorted.length))];
}

const lat = [];
let marker = null;
let polls = 0;

const startCount = coll.estimatedDocumentCount();
const tStart = Date.now();
const tEnd = tStart + DURATION_S * 1000;

// Only documents inserted after this point are measured.
const top = coll.find({}, { _id: 1 }).sort({ $natural: -1 }).limit(1).toArray();
if (top.length > 0) marker = top[0]._id;

while (Date.now() < tEnd) {
  const cur = coll.find({}, { order_ts: 1 }).sort({ $natural: -1 }).batchSize(5000);
  let seenAt = null;
  let newMarker = null;
  while (cur.hasNext()) {
    const d = cur.next();
    if (seenAt === null) seenAt = Date.now();
    if (newMarker === null) newMarker = d._id;
    if (marker !== null && d._id.equals(marker)) break;
    lat.push(seenAt - d.order_ts.getTime());
  }
  cur.close();
  if (newMarker !== null) marker = newMarker;
  polls++;
  sleep(POLL_MS);
}

const elapsedS = (Date.now() - tStart) / 1000;
const docs = coll.estimatedDocumentCount() - startCount;
lat.sort((a, b) => a - b);
const sum = lat.reduce((a, b) => a + b, 0);

print(
  JSON.stringify({
    elapsed_s: elapsedS,
    polls: polls,
    docs_in_collection: docs,
    ingest_docs_per_s: docs / elapsedS,
    measured_docs: lat.length,
    negative_latencies: lat.filter((x) => x < 0).length,
    latency_ms: {
      min: lat.length ? lat[0] : null,
      mean: lat.length ? sum / lat.length : null,
      p50: pct(lat, 50),
      p90: pct(lat, 90),
      p95: pct(lat, 95),
      p99: pct(lat, 99),
      max: lat.length ? lat[lat.length - 1] : null,
    },
  })
);
