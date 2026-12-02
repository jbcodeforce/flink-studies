#!/usr/bin/env bash
# ---------------------------------------------------------------------------
# cp-apple-container-start.sh
#
# Start Confluent Platform services using the Apple Container CLI.
# Services mirror cp-docker-compose.yaml; they share a user-defined network
# so containers resolve each other by hostname (broker, schema-registry, …).
#
# Usage: ./cp-apple-container-start.sh [--stop | --status]
#   --stop    Stop and delete all CP containers and the network
#   --status  Show running CP containers
# ---------------------------------------------------------------------------
set -euo pipefail

NETWORK="cp-net"

CONTAINERS=(broker schema-registry connect control-center rest-proxy)

# ---------------------------------------------------------------------------
# Helper: wait until an HTTP endpoint returns 200
# ---------------------------------------------------------------------------
wait_http() {
  local name="$1" url="$2" retries="${3:-30}" delay="${4:-5}"
  echo "  Waiting for $name ($url) ..."
  for i in $(seq 1 "$retries"); do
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
  echo "==> Stopping Confluent Platform containers ..."
  for c in "${CONTAINERS[@]}"; do
    if container ps --all --format '{{.Name}}' 2>/dev/null | grep -q "^${c}$"; then
      echo "  Removing $c"
      container stop "$c" 2>/dev/null || true
      container rm   "$c" 2>/dev/null || true
    fi
  done
  container network rm "$NETWORK" 2>/dev/null || true
  echo "Done."
  exit 0
fi

# ---------------------------------------------------------------------------
# --status
# ---------------------------------------------------------------------------
if [[ "${1:-}" == "--status" ]]; then
  container ps --all | grep -E "NAME|$(IFS='|'; echo "${CONTAINERS[*]}")" || true
  exit 0
fi

# ---------------------------------------------------------------------------
# Create shared network (idempotent)
# ---------------------------------------------------------------------------
echo "==> Creating network '$NETWORK' ..."
container network create "$NETWORK" 2>/dev/null || echo "  (already exists)"

# ---------------------------------------------------------------------------
# 1. broker  (KRaft – no ZooKeeper)
# ---------------------------------------------------------------------------
echo ""
echo "==> Starting broker ..."
container run -d \
  --name broker \
  --hostname broker \
  --network "$NETWORK" \
  -p 9092:9092 \
  -p 9101:9101 \
  -e KAFKA_NODE_ID=1 \
  -e KAFKA_LISTENER_SECURITY_PROTOCOL_MAP='CONTROLLER:PLAINTEXT,PLAINTEXT:PLAINTEXT,PLAINTEXT_HOST:PLAINTEXT' \
  -e KAFKA_ADVERTISED_LISTENERS='PLAINTEXT://broker:29092,PLAINTEXT_HOST://localhost:9092' \
  -e KAFKA_OFFSETS_TOPIC_REPLICATION_FACTOR=1 \
  -e KAFKA_GROUP_INITIAL_REBALANCE_DELAY_MS=0 \
  -e KAFKA_TRANSACTION_STATE_LOG_MIN_ISR=1 \
  -e KAFKA_TRANSACTION_STATE_LOG_REPLICATION_FACTOR=1 \
  -e KAFKA_JMX_PORT=9101 \
  -e KAFKA_JMX_HOSTNAME=localhost \
  -e KAFKA_PROCESS_ROLES='broker,controller' \
  -e KAFKA_CONTROLLER_QUORUM_VOTERS='1@broker:29093' \
  -e KAFKA_LISTENERS='PLAINTEXT://broker:29092,CONTROLLER://broker:29093,PLAINTEXT_HOST://0.0.0.0:9092' \
  -e KAFKA_INTER_BROKER_LISTENER_NAME='PLAINTEXT' \
  -e KAFKA_CONTROLLER_LISTENER_NAMES='CONTROLLER' \
  -e KAFKA_LOG_DIRS='/tmp/kraft-combined-logs' \
  -e CLUSTER_ID='MkU3OEVBNTcwNTJENDM2Qk' \
  confluentinc/cp-kafka:7.9.11

# Kafka exposes no stable HTTP health endpoint on the external port,
# so we give it a fixed grace period before starting dependants.
echo "  Waiting 20s for broker to initialise ..."
sleep 20

# ---------------------------------------------------------------------------
# 2. schema-registry
# ---------------------------------------------------------------------------
echo ""
echo "==> Starting schema-registry ..."
container run -d \
  --name schema-registry \
  --hostname schema-registry \
  --network "$NETWORK" \
  -p 8081:8081 \
  -e SCHEMA_REGISTRY_HOST_NAME=schema-registry \
  -e SCHEMA_REGISTRY_KAFKASTORE_BOOTSTRAP_SERVERS='broker:29092' \
  -e SCHEMA_REGISTRY_LISTENERS='http://0.0.0.0:8081' \
  confluentinc/cp-schema-registry:7.9.11

wait_http "schema-registry" "http://localhost:8081/subjects"

# ---------------------------------------------------------------------------
# 3. connect
# ---------------------------------------------------------------------------
echo ""
echo "==> Starting connect ..."
container run -d \
  --name connect \
  --hostname connect \
  --network "$NETWORK" \
  -p 8083:8083 \
  -e CONNECT_BOOTSTRAP_SERVERS='broker:29092' \
  -e CONNECT_REST_ADVERTISED_HOST_NAME=connect \
  -e CONNECT_GROUP_ID=compose-connect-group \
  -e CONNECT_CONFIG_STORAGE_TOPIC=docker-connect-configs \
  -e CONNECT_CONFIG_STORAGE_REPLICATION_FACTOR=1 \
  -e CONNECT_OFFSET_FLUSH_INTERVAL_MS=10000 \
  -e CONNECT_OFFSET_STORAGE_TOPIC=docker-connect-offsets \
  -e CONNECT_OFFSET_STORAGE_REPLICATION_FACTOR=1 \
  -e CONNECT_STATUS_STORAGE_TOPIC=docker-connect-status \
  -e CONNECT_STATUS_STORAGE_REPLICATION_FACTOR=1 \
  -e CONNECT_KEY_CONVERTER=org.apache.kafka.connect.storage.StringConverter \
  -e CONNECT_VALUE_CONVERTER=io.confluent.connect.avro.AvroConverter \
  -e CONNECT_VALUE_CONVERTER_SCHEMA_REGISTRY_URL='http://schema-registry:8081' \
  -e CLASSPATH='/usr/share/java/monitoring-interceptors/monitoring-interceptors-7.7.1.jar' \
  -e CONNECT_PRODUCER_INTERCEPTOR_CLASSES='io.confluent.monitoring.clients.interceptor.MonitoringProducerInterceptor' \
  -e CONNECT_CONSUMER_INTERCEPTOR_CLASSES='io.confluent.monitoring.clients.interceptor.MonitoringConsumerInterceptor' \
  -e CONNECT_PLUGIN_PATH='/usr/share/java,/usr/share/confluent-hub-components' \
  -e CONNECT_LOG4J_LOGGERS='org.apache.zookeeper=ERROR,org.I0Itec.zkclient=ERROR,org.reflections=ERROR' \
  cnfldemos/cp-server-connect-datagen:0.6.4-7.6.0

wait_http "connect" "http://localhost:8083/connectors"

# ---------------------------------------------------------------------------
# 4. rest-proxy
# ---------------------------------------------------------------------------
echo ""
echo "==> Starting rest-proxy ..."
container run -d \
  --name rest-proxy \
  --hostname rest-proxy \
  --network "$NETWORK" \
  -p 8082:8082 \
  -e KAFKA_REST_HOST_NAME=rest-proxy \
  -e KAFKA_REST_BOOTSTRAP_SERVERS='broker:29092' \
  -e KAFKA_REST_LISTENERS='http://0.0.0.0:8082' \
  -e KAFKA_REST_SCHEMA_REGISTRY_URL='http://schema-registry:8081' \
  confluentinc/cp-kafka-rest:7.9.11

wait_http "rest-proxy" "http://localhost:8082/topics"

# ---------------------------------------------------------------------------
# 5. control-center
# ---------------------------------------------------------------------------
echo ""
echo "==> Starting control-center ..."
container run -d \
  --name control-center \
  --hostname control-center \
  --network "$NETWORK" \
  -p 9021:9021 \
  -e CONTROL_CENTER_BOOTSTRAP_SERVERS='broker:29092' \
  -e CONTROL_CENTER_CONNECT_CONNECT-DEFAULT_CLUSTER='connect:8083' \
  -e CONTROL_CENTER_CONNECT_HEALTHCHECK_ENDPOINT='/connectors' \
  -e CONTROL_CENTER_SCHEMA_REGISTRY_URL='http://schema-registry:8081' \
  -e CONTROL_CENTER_REPLICATION_FACTOR=1 \
  -e CONTROL_CENTER_INTERNAL_TOPICS_PARTITIONS=1 \
  -e CONTROL_CENTER_MONITORING_INTERCEPTOR_TOPIC_PARTITIONS=1 \
  -e CONFLUENT_METRICS_TOPIC_REPLICATION=1 \
  -e PORT=9021 \
  confluentinc/cp-enterprise-control-center:7.9.11

wait_http "control-center" "http://localhost:9021/healthcheck" 40 5

# ---------------------------------------------------------------------------
# Summary
# ---------------------------------------------------------------------------
echo ""
echo "==> All services are up:"
echo ""
echo "  Kafka broker      localhost:9092"
echo "  Schema Registry   http://localhost:8081"
echo "  Kafka Connect     http://localhost:8083"
echo "  REST Proxy        http://localhost:8082"
echo "  Control Center    http://localhost:9021"
echo ""
echo "Stop with:  ./cp-apple-container-start.sh --stop"
