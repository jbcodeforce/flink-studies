#!/usr/bin/env bash
# ---------------------------------------------------------------------------
# start-containers.sh
#
# Start the Flink OSS 1.20 + MongoDB stack using the Apple Container CLI.
# Services mirror docker-compose.yaml; they share a user-defined network so
# containers resolve each other by name (mongo, jobmanager, taskmanager).
#
# Credentials come from .env (copy .env.example). Ports are bound to localhost.
#
# Usage: ./start-containers.sh [--stop | --status]
#   --stop    Stop and delete all containers, the network and the MongoDB volume
#   --status  Show the demo containers
# ---------------------------------------------------------------------------
set -euo pipefail

cd "$(dirname "${BASH_SOURCE[0]}")"

NETWORK="mongo_demo_net"
VOLUME="mongo_data"
FLINK_IMAGE="flink:1.20.5-scala_2.12-java17"
MONGO_IMAGE="mongo:8.0"

# Container names match the compose service names.
# Start order: mongo -> jobmanager -> taskmanager. Stop in reverse.
CONTAINERS=(mongo jobmanager taskmanager)

# The Flink containers also run with --no-dns. With the CLI's embedded DNS, a lookup of another
# container's IP (getent hosts 192.168.66.4) took 10 s, and jobs restarted in a loop because the
# slot was freed 10 s after allocation, before the tasks deployed. Without it the job runs and
# checkpoints. The exact cause inside Flink was not isolated. The /etc/hosts entries below are
# enough for name resolution.
#
# The Flink image needs ~1.7 GB (taskmanager.memory.process.size=1728m,
# jobmanager 1600m) but the container CLI defaults to 1 GB per container.
FLINK_MEMORY="2G"

# ---------------------------------------------------------------------------
# Helper: IPv4 address of a running container.
# Short names ("mongo", "jobmanager") are NOT resolvable between containers with
# the container CLI, so the Flink containers get /etc/hosts entries instead.
# ---------------------------------------------------------------------------
container_ip() {
  container ls | awk -v n="$1" '$1 == n { split($6, a, "/"); print a[1] }'
}

# ---------------------------------------------------------------------------
# Helper: wait until an HTTP endpoint returns 200
# ---------------------------------------------------------------------------
wait_http() {
  local name="$1" url="$2" retries="${3:-30}" delay="${4:-5}"
  echo "  Waiting for $name ($url) ..."
  for _ in $(seq 1 "$retries"); do
    if curl -sf --max-time 3 "$url" > /dev/null 2>&1; then
      echo "  ✓ $name is ready"
      return 0
    fi
    sleep "$delay"
  done
  echo "  ✗ Timed out waiting for $name" >&2
  return 1
}

# ---------------------------------------------------------------------------
# --stop
# ---------------------------------------------------------------------------
if [[ "${1:-}" == "--stop" ]]; then
  echo "==> Stopping Flink + MongoDB containers ..."
  for ((i=${#CONTAINERS[@]}-1; i>=0; i--)); do
    c="${CONTAINERS[$i]}"
    if container ls --all 2>/dev/null | awk 'NR>1 {print $1}' | grep -qx "$c"; then
      echo "  Removing $c"
      container stop "$c" 2>/dev/null || true
      container rm   "$c" 2>/dev/null || true
    fi
  done
  container network rm "$NETWORK" 2>/dev/null || true
  container volume rm "$VOLUME" 2>/dev/null || true
  echo "Done."
  exit 0
fi

# ---------------------------------------------------------------------------
# --status
# ---------------------------------------------------------------------------
if [[ "${1:-}" == "--status" ]]; then
  container ls --all | grep -E "ID|NAME|$(IFS='|'; echo "${CONTAINERS[*]}")" || true
  exit 0
fi

# ---------------------------------------------------------------------------
# Load credentials from .env (same file docker compose reads)
# ---------------------------------------------------------------------------
if [[ ! -f .env ]]; then
  cp .env.example .env
  echo "Created .env from .env.example: edit MONGO_PASSWORD, then re-run." >&2
  exit 1
fi
set -a
# shellcheck disable=SC1091
. ./.env
set +a
: "${MONGO_USER:?set MONGO_USER in .env}"
: "${MONGO_PASSWORD:?set MONGO_PASSWORD in .env}"

# ---------------------------------------------------------------------------
# Create shared network and volume (idempotent)
# ---------------------------------------------------------------------------
echo "==> Creating network '$NETWORK' and volume '$VOLUME' ..."
container network create "$NETWORK" 2>/dev/null || echo "  network (already exists)"
container volume create "$VOLUME" 2>/dev/null || echo "  volume (already exists)"

# ---------------------------------------------------------------------------
# 1. mongo
# ---------------------------------------------------------------------------
echo ""
echo "==> Starting mongo ..."
container run -d \
  --name mongo \
  --network "$NETWORK" \
  -p 127.0.0.1:27017:27017 \
  -e MONGO_INITDB_ROOT_USERNAME="$MONGO_USER" \
  -e MONGO_INITDB_ROOT_PASSWORD="$MONGO_PASSWORD" \
  -v "$VOLUME":/data/db \
  "$MONGO_IMAGE"

# Mongo has no HTTP endpoint: replicate the compose healthcheck (mongosh ping).
echo "  Waiting for mongo (mongosh ping) ..."
mongo_ready=0
for _ in $(seq 1 30); do
  if container exec mongo mongosh --quiet --eval "db.adminCommand('ping').ok" \
      > /dev/null 2>&1; then
    mongo_ready=1
    echo "  ✓ mongo is ready"
    break
  fi
  sleep 5
done
if [[ "$mongo_ready" -ne 1 ]]; then
  echo "  ✗ Timed out waiting for mongo" >&2
  exit 1
fi

MONGO_IP="$(container_ip mongo)"
[[ -n "$MONGO_IP" ]] || { echo "  ✗ cannot find mongo IP" >&2; exit 1; }

# ---------------------------------------------------------------------------
# 2. jobmanager
# ---------------------------------------------------------------------------
echo ""
echo "==> Starting jobmanager ..."
mkdir -p table-api-java/target
container run -d \
  --name jobmanager \
  --network "$NETWORK" \
  -m "$FLINK_MEMORY" \
  --no-dns \
  -p 127.0.0.1:8081:8081 \
  -e MONGO_URI="mongodb://${MONGO_USER}:${MONGO_PASSWORD}@mongo:27017/?authSource=admin" \
  -e FLINK_PROPERTIES=$'jobmanager.rpc.address: jobmanager\n' \
  --mount type=bind,source="$PWD/table-api-java/target",target=/jobs,readonly \
  --entrypoint /bin/bash \
  "$FLINK_IMAGE" \
  -c "echo '$MONGO_IP mongo' >> /etc/hosts; exec /docker-entrypoint.sh jobmanager"

wait_http "jobmanager" "http://localhost:8081/overview"
JOBMANAGER_IP="$(container_ip jobmanager)"
[[ -n "$JOBMANAGER_IP" ]] || { echo "  ✗ cannot find jobmanager IP" >&2; exit 1; }

# ---------------------------------------------------------------------------
# 3. taskmanager (needs to resolve jobmanager for Flink RPC and mongo for the sink)
# ---------------------------------------------------------------------------
echo ""
echo "==> Starting taskmanager ..."
container run -d \
  --name taskmanager \
  --network "$NETWORK" \
  -m "$FLINK_MEMORY" \
  --no-dns \
  -e FLINK_PROPERTIES=$'jobmanager.rpc.address: jobmanager\ntaskmanager.numberOfTaskSlots: 4\n' \
  --entrypoint /bin/bash \
  "$FLINK_IMAGE" \
  -c "echo '$MONGO_IP mongo' >> /etc/hosts; echo '$JOBMANAGER_IP jobmanager' >> /etc/hosts; exec /docker-entrypoint.sh taskmanager"

echo "  Waiting for taskmanager to register with jobmanager ..."
tm_ready=0
for _ in $(seq 1 30); do
  if curl -sf --max-time 3 "http://localhost:8081/taskmanagers" | grep -q '"id"'; then
    tm_ready=1
    echo "  ✓ taskmanager registered"
    break
  fi
  sleep 3
done
if [[ "$tm_ready" -ne 1 ]]; then
  echo "  ✗ taskmanager did not register (see: container logs taskmanager)" >&2
  exit 1
fi

# ---------------------------------------------------------------------------
# Summary
# ---------------------------------------------------------------------------
echo ""
echo "==> All services are up:"
echo ""
echo "  Flink UI          http://localhost:8081"
echo "  MongoDB           mongodb://localhost:27017 (user: $MONGO_USER)"
echo ""
echo "Submit job:  container exec jobmanager flink run -d /jobs/mongo-sink-job.jar"
echo "Stop with:   ./start-containers.sh --stop"
