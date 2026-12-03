#!/usr/bin/env bash
# ---------------------------------------------------------------------------
# perf.sh: measure throughput and latency of the Flink -> MongoDB sink.
#
# For each target rate in RATES the script: cancels running jobs and empties the collections, submits
# the job with ROWS_PER_SECOND=<rate>, waits WARMUP seconds, then for DURATION seconds collects
#   - Mongo side:  ingest rate and write-to-visible latency of orders_raw (perf/ingest-latency.js)
#   - Flink side:  sink input rate, busy / back-pressure ratio per operator, sink send time (REST API)
#   - checkpoint end-to-end duration
# and prints one markdown table row per rate. The stack must be up (make container-up or make up).
#
# Settings (environment variables):
#   RUNTIME=container|compose  how to reach the containers (default container)
#   RATES="100 1000 5000"      target orders/s, one run per value
#   DURATION=60  WARMUP=20     seconds
#   PARALLELISM=1              parallelism of the job (the taskmanager has 4 slots)
#   FLUSH_ROWS=100 FLUSH_INTERVAL=2s   MongoDB sink buffering
#   POLL_MS=100                latency sampler poll period
#
# Requires: curl, jq.
# ---------------------------------------------------------------------------
set -euo pipefail

cd "$(dirname "${BASH_SOURCE[0]}")/.."

RUNTIME="${RUNTIME:-container}"
RATES="${RATES:-100 1000 5000}"
DURATION="${DURATION:-60}"
WARMUP="${WARMUP:-20}"
PARALLELISM="${PARALLELISM:-1}"
FLUSH_ROWS="${FLUSH_ROWS:-100}"
FLUSH_INTERVAL="${FLUSH_INTERVAL:-2s}"
POLL_MS="${POLL_MS:-100}"

FLINK_URL="http://localhost:8081"
JOB_JAR="/jobs/mongo-sink-job.jar"
MONGO_DB="shop"
SAMPLE_EVERY=2

for tool in curl jq; do
  command -v "$tool" > /dev/null || { echo "$tool is required" >&2; exit 1; }
done
[[ -f .env ]] || { echo "missing .env (run make up or make container-up first)" >&2; exit 1; }
set -a
# shellcheck disable=SC1091
. ./.env
set +a

ENVARGS=()
# Run a command in a service container. Extra "-e K=V" options go in ENVARGS.
xexec() {
  local svc="$1"; shift
  if [[ "$RUNTIME" == "compose" ]]; then
    docker compose exec -T ${ENVARGS[@]+"${ENVARGS[@]}"} "$svc" "$@"
  else
    container exec ${ENVARGS[@]+"${ENVARGS[@]}"} "$svc" "$@"
  fi
}

mongosh_run() { # mongosh_run <js code>
  xexec mongo mongosh --quiet -u "$MONGO_USER" -p "$MONGO_PASSWORD" \
    --authenticationDatabase admin "$MONGO_DB" --eval "$1"
}

JOB_ID=""
cancel_job() {
  if [[ -n "$JOB_ID" ]]; then
    curl -sf -X PATCH "$FLINK_URL/jobs/$JOB_ID?mode=cancel" > /dev/null || true
    JOB_ID=""
  fi
}
trap cancel_job EXIT

cancel_running_jobs() {
  local j
  for j in $(curl -sf "$FLINK_URL/jobs" | jq -r '.jobs[] | select(.status=="RUNNING" or .status=="RESTARTING") | .id'); do
    curl -sf -X PATCH "$FLINK_URL/jobs/$j?mode=cancel" > /dev/null || true
  done
  sleep 3
}

# metric <vertex-id> <metric-id> <field: sum|avg|max>  -> number or empty
metric() {
  curl -sfg "$FLINK_URL/jobs/$JOB_ID/vertices/$1/subtasks/metrics?get=$2" 2> /dev/null \
    | jq -r --arg f "$3" '.[0][$f] // empty' 2> /dev/null || true
}

# Average of the numeric values in column $1 of file $2 (empty when no value).
col_avg() {
  awk -F'\t' -v c="$1" '$c ~ /^-?[0-9.]+([eE][-+]?[0-9]+)?$/ {s+=$c; n++} END {if (n) printf "%.1f", s/n}' "$2"
}

# busyTimeMsPerSecond-style metrics are ms per second: /10 gives a percentage ("-" when unavailable).
pct10() { if [[ -z "${1:-}" ]]; then echo "-"; else awk -v v="$1" 'BEGIN{printf "%.0f", v/10}'; fi; }

fmt() { if [[ -z "${1:-}" || "${1:-}" == "null" ]]; then echo "-"; else printf "%.0f" "$1"; fi; }

curl -sf "$FLINK_URL/taskmanagers" | jq -e '.taskmanagers | length > 0' > /dev/null \
  || { echo "no taskmanager registered at $FLINK_URL: is the stack up?" >&2; exit 1; }

JS_LATENCY="const DB_NAME='$MONGO_DB', DURATION_S=$DURATION, POLL_MS=$POLL_MS; $(cat perf/ingest-latency.js)"
SUMMARY=()

echo "==> perf: rates=[$RATES] duration=${DURATION}s warmup=${WARMUP}s parallelism=$PARALLELISM flush=$FLUSH_ROWS rows/$FLUSH_INTERVAL runtime=$RUNTIME"

for RATE in $RATES; do
  echo ""
  echo "==> target ${RATE} orders/s"
  cancel_running_jobs
  mongosh_run 'db.orders_raw.drop(); db.customer_totals.drop();' > /dev/null

  ENVARGS=(-e "ROWS_PER_SECOND=$RATE" -e "ORDER_ID_KIND=random" -e "PARALLELISM=$PARALLELISM"
           -e "SINK_FLUSH_MAX_ROWS=$FLUSH_ROWS" -e "SINK_FLUSH_INTERVAL=$FLUSH_INTERVAL")
  SUBMIT_OUT="$(xexec jobmanager flink run -d "$JOB_JAR" 2>&1)"
  ENVARGS=()
  JOB_ID="$(grep -oE 'JobID [0-9a-f]{32}' <<< "$SUBMIT_OUT" | awk '{print $2}')"
  [[ -n "$JOB_ID" ]] || { echo "submit failed:" >&2; echo "$SUBMIT_OUT" >&2; exit 1; }
  echo "  job $JOB_ID submitted, warming up ${WARMUP}s"
  sleep "$WARMUP"

  state="$(curl -sf "$FLINK_URL/jobs/$JOB_ID" | jq -r .state)"
  [[ "$state" == "RUNNING" ]] || { echo "  job is $state after warmup, aborting this rate" >&2; cancel_job; continue; }

  VERTICES="$(curl -sf "$FLINK_URL/jobs/$JOB_ID" | jq -r '.vertices[] | "\(.id)\t\(.name)"')"
  SRC_V="$(awk -F'\t' '$2 ~ /^Source/ {print $1}' <<< "$VERTICES")"
  WRT_V="$(awk -F'\t' '$2 ~ /^orders_raw/ {print $1}' <<< "$VERTICES")"
  AGG_V="$(awk -F'\t' '$2 ~ /GroupAggregate/ {print $1}' <<< "$VERTICES")"
  SEND_KEY="$(curl -sf "$FLINK_URL/jobs/$JOB_ID/vertices/$WRT_V/subtasks/metrics" | jq -r '.[].id | select(endswith("currentSendTime"))' | head -1)"

  echo "  sampling ${DURATION}s"
  LAT_OUT="$(mktemp)"; FLINK_TSV="$(mktemp)"; COUNTER_TSV="$(mktemp)"
  # Execute the latency assessement in mongo container
  xexec mongo mongosh --quiet -u "$MONGO_USER" -p "$MONGO_PASSWORD" --authenticationDatabase admin \
    "$MONGO_DB" --eval "$JS_LATENCY" > "$LAT_OUT" 2>&1 &
  LAT_PID=$!

  while kill -0 "$LAT_PID" 2> /dev/null; do
    printf '%s\t%s\n' "$(date +%s)" "$(metric "$WRT_V" numRecordsIn sum)" >> "$COUNTER_TSV"
    printf '%s\t%s\t%s\t%s\t%s\t%s\n' \
      "" \
      "$(metric "$SRC_V" backPressuredTimeMsPerSecond avg)" \
      "$(metric "$SRC_V" busyTimeMsPerSecond avg)" \
      "$(metric "$WRT_V" busyTimeMsPerSecond avg)" \
      "$(metric "$AGG_V" busyTimeMsPerSecond avg)" \
      "$(metric "$WRT_V" "$SEND_KEY" avg)" >> "$FLINK_TSV"
    sleep "$SAMPLE_EVERY"
  done
  wait "$LAT_PID" || true
  # The REST API serves metrics cached for ~10 s, so a start/end snapshot is skewed by up to 10 s. Use
  # the first and last moments the cumulative counter changed instead.
  WRT_RPS="$(awk -F'\t' '$2 ~ /^[0-9.eE+]+$/ { if (have && $2 != prev) { if (!n) { t0 = $1; v0 = $2 } t1 = $1; v1 = $2; n++ } prev = $2; have = 1 }
    END { if (n >= 2 && t1 > t0) printf "%.1f", (v1 - v0) / (t1 - t0) }' "$COUNTER_TSV")"

  CKPT="$(curl -sf "$FLINK_URL/jobs/$JOB_ID/checkpoints" | jq -c '{p50: .summary.end_to_end_duration.p50, max: .summary.end_to_end_duration.max, failed: .counts.failed}')"
  LAT_JSON="$(tail -n 1 "$LAT_OUT")"
  if ! jq -e . <<< "$LAT_JSON" > /dev/null 2>&1; then
    echo "  latency sampler failed:" >&2; cat "$LAT_OUT" >&2
    cancel_job; rm -f "$LAT_OUT" "$FLINK_TSV" "$COUNTER_TSV"; continue
  fi

  INGEST="$(jq -r .ingest_docs_per_s <<< "$LAT_JSON")"
  P50="$(jq -r .latency_ms.p50 <<< "$LAT_JSON")"; P95="$(jq -r .latency_ms.p95 <<< "$LAT_JSON")"
  P99="$(jq -r .latency_ms.p99 <<< "$LAT_JSON")"; PMAX="$(jq -r .latency_ms.max <<< "$LAT_JSON")"
  NEG="$(jq -r .negative_latencies <<< "$LAT_JSON")"
  SRC_BP="$(col_avg 2 "$FLINK_TSV")"
  WRT_BUSY="$(col_avg 4 "$FLINK_TSV")"; AGG_BUSY="$(col_avg 5 "$FLINK_TSV")"
  SEND_MS="$(col_avg 6 "$FLINK_TSV")"
  CK_P50="$(jq -r .p50 <<< "$CKPT")"; CK_MAX="$(jq -r .max <<< "$CKPT")"; CK_FAIL="$(jq -r .failed <<< "$CKPT")"

  echo "  mongo ingest ${INGEST%.*} docs/s | sink in ${WRT_RPS:--} rec/s | latency p50/p95/p99/max = $(fmt "$P50")/$(fmt "$P95")/$(fmt "$P99")/$(fmt "$PMAX") ms | negative latencies: $NEG"
  SUMMARY+=("| $RATE | $(fmt "$INGEST") | $(fmt "$WRT_RPS") | $(pct10 "$SRC_BP") | $(pct10 "$WRT_BUSY") | $(pct10 "$AGG_BUSY") | $(fmt "$SEND_MS") | $(fmt "$P50") | $(fmt "$P95") | $(fmt "$P99") | $(fmt "$PMAX") | $(fmt "$CK_P50") / $(fmt "$CK_MAX") (failed $CK_FAIL) |")

  cancel_job
  rm -f "$LAT_OUT" "$FLINK_TSV" "$COUNTER_TSV"
done

echo ""
echo "## Results (parallelism=$PARALLELISM, flush=$FLUSH_ROWS rows / $FLUSH_INTERVAL, ${DURATION}s per rate)"
echo ""
echo "| Target orders/s | Mongo ingest docs/s | Sink in rec/s | Source backpressure % | Sink busy % | Aggregate busy % | Sink send ms | Latency p50 ms | p95 ms | p99 ms | max ms | Checkpoint p50 / max ms |"
echo "|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---|"
if [[ ${#SUMMARY[@]} -gt 0 ]]; then printf '%s\n' "${SUMMARY[@]}"; fi
