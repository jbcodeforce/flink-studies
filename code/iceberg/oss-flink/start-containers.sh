#!/usr/bin/env bash
# Start / stop the lab with the Apple `container` CLI (macOS).
# Hand translation of docker-compose.yaml: Compose wins on any difference.
# Containers of one `container` network do not resolve each other by name, so endpoints are container IPs,
# written to output/endpoints.env for render.py and lab.py.
#
# Usage: ./start-containers.sh [up|down|status]   (default: up)
set -euo pipefail
cd "$(dirname "$0")"

[ -f .env ] || cp .env.example .env
set -a; . ./.env; set +a
NETWORK=iceberg_net
FLINK_IMAGE=iceberg-flink:2.3.1
CONTAINERS=(taskmanager jobmanager polaris object-store)

ip_of() { container inspect "$1" | grep -o '"ipv4Address" *: *"[0-9.]*' | head -1 | grep -o '[0-9.]*$'; }
remove() { container stop "$1" >/dev/null 2>&1 || true; container delete "$1" >/dev/null 2>&1 || true; }

down() {
  for c in "${CONTAINERS[@]}"; do remove "$c"; done
  container network delete "$NETWORK" >/dev/null 2>&1 || true
  echo "Stopped and removed the lab containers."
}

status() { container list --all | grep -E "^ID|$(IFS='|'; echo "${CONTAINERS[*]}")" || true; }

wait_http() {  # url, label
  echo -n "Waiting for $2"
  for _ in $(seq 1 90); do curl -sf "$1" >/dev/null 2>&1 && { echo " ok"; return 0; }; echo -n "."; sleep 2; done
  echo " not ready"; exit 1
}

up() {
  container system status >/dev/null 2>&1 || container system start
  container network inspect "$NETWORK" >/dev/null 2>&1 || container network create "$NETWORK"
  for c in "${CONTAINERS[@]}"; do remove "$c"; done
  mkdir -p output

  container image inspect "$FLINK_IMAGE" >/dev/null 2>&1 || container build -t "$FLINK_IMAGE" .

  container run -d --name object-store --network "$NETWORK" -p 9000:9000 -p 9001:9001 \
    -e RUSTFS_ACCESS_KEY="$S3_ACCESS_KEY" -e RUSTFS_SECRET_KEY="$S3_SECRET_KEY" rustfs/rustfs:1.0.0
  wait_http http://localhost:9000/health/ready object-store
  # Same as the create-bucket service of the Compose file, from the host (the CLI has no depends_on).
  curl -sf -o /dev/null --aws-sigv4 "aws:amz:$S3_REGION:s3" --user "$S3_ACCESS_KEY:$S3_SECRET_KEY" --head "http://localhost:9000/$S3_BUCKET" || \
    curl -sSf --aws-sigv4 "aws:amz:$S3_REGION:s3" --user "$S3_ACCESS_KEY:$S3_SECRET_KEY" -X PUT "http://localhost:9000/$S3_BUCKET"
  STORE_IP=$(ip_of object-store)

  container run -d --name polaris --network "$NETWORK" -p 8181:8181 -p 8182:8182 -m 2g \
    -e POLARIS_BOOTSTRAP_CREDENTIALS="$POLARIS_REALM,$POLARIS_ROOT_ID,$POLARIS_ROOT_SECRET" \
    -e AWS_ACCESS_KEY_ID="$S3_ACCESS_KEY" -e AWS_SECRET_ACCESS_KEY="$S3_SECRET_KEY" -e AWS_REGION="$S3_REGION" \
    apache/polaris:1.9.1
  POLARIS_IP=$(ip_of polaris)

  # The JobManager binds its RPC port on the address `jobmanager` resolves to: map that name to its own IP before it starts.
  container run -d --name jobmanager --network "$NETWORK" -p 8081:8081 -m 2g -v "$PWD/output:/opt/output" \
    -e FLINK_PROPERTIES=$'jobmanager.rpc.address: jobmanager\nparallelism.default: 1' \
    --user root --entrypoint /bin/sh "$FLINK_IMAGE" -c 'echo "$(hostname -i) jobmanager" >> /etc/hosts; exec /docker-entrypoint.sh jobmanager'
  JM_IP=$(ip_of jobmanager)

  container run -d --name taskmanager --network "$NETWORK" -m 4g -v "$PWD/output:/opt/output" \
    -e FLINK_PROPERTIES=$'jobmanager.rpc.address: jobmanager\ntaskmanager.numberOfTaskSlots: 8\ntaskmanager.memory.process.size: 3g\nparallelism.default: 1' \
    --user root --entrypoint /bin/sh "$FLINK_IMAGE" -c "echo '$JM_IP jobmanager' >> /etc/hosts; exec /docker-entrypoint.sh taskmanager"

  # Reverse DNS of a container IP takes 10 s to time out on this network, which equals Flink's slot timeout and
  # makes every job deployment fail: map all container IPs to names in the Flink containers.
  TM_IP=$(ip_of taskmanager)
  for c in jobmanager taskmanager; do
    container exec "$c" sh -c "printf '%s\n' '$JM_IP jobmanager' '$TM_IP taskmanager' '$POLARIS_IP polaris' '$STORE_IP object-store' >> /etc/hosts"
  done

  printf 'S3_ENDPOINT=http://%s:9000\nPOLARIS_URI=http://%s:8181\n' "$STORE_IP" "$POLARIS_IP" > output/endpoints.env
  wait_http http://localhost:8182/q/health/ready polaris
  wait_http http://localhost:8081/overview "Flink"

  cat <<MSG

The lab is up (run \`make setup\` next):
  Flink UI    : http://localhost:8081
  Polaris     : http://localhost:8181 (management http://localhost:8182)
  Object store: http://localhost:9000 (console http://localhost:9001, $S3_ACCESS_KEY/$S3_SECRET_KEY)
MSG
}

case "${1:-up}" in
  up) up ;;
  down) down ;;
  status) status ;;
  *) echo "Usage: $0 [up|down|status]" >&2; exit 1 ;;
esac
