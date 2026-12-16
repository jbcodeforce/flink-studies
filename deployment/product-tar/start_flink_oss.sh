#!/usr/bin/env bash
# Start a local Apache Flink OSS cluster from the tarball installed by install-flink-local.sh:
#   - 1 JobManager        (REST on localhost:8081)
#   - 1 SQL Gateway       (REST on localhost:8084)
#
# Usage (callable from any directory):
#   deployment/product-tar/start_flink_oss.sh [start|stop|status] [flink-version]
#   e.g. start_flink_oss.sh start 2.3.0   -> uses deployment/product-tar/flink-2.3.0
#
# Version resolution: 2nd argument, else $FLINK_VERSION, else latest flink-* folder next to this script.
#
# Environment overrides:
#   FLINK_VERSION          Flink version (same as the 2nd argument)
#   FLINK_HOME             Flink install dir (takes precedence over any version)
#   JM_REST_PORT           JobManager REST port (default 8081)
#   SQL_GATEWAY_PORT       SQL Gateway REST port (default 8084)
#   WAIT_SECONDS           startup timeout per endpoint (default 30)
#
# Once started, a script can use:
#   $FLINK_HOME/bin/sql-client.sh gateway --endpoint http://localhost:8084

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
JM_REST_PORT="${JM_REST_PORT:-8081}"
SQL_GATEWAY_PORT="${SQL_GATEWAY_PORT:-8084}"
WAIT_SECONDS="${WAIT_SECONDS:-30}"

ACTION="${1:-start}"
FLINK_VERSION="${2:-${FLINK_VERSION:-}}"
if [ -z "${FLINK_HOME:-}" ]; then
  if [ -n "$FLINK_VERSION" ]; then
    FLINK_HOME="$SCRIPT_DIR/flink-$FLINK_VERSION"
  else
    FLINK_HOME="$(ls -d "$SCRIPT_DIR"/flink-[0-9]* 2>/dev/null | sort -V | tail -n 1 || true)"
  fi
fi
if [ -z "$FLINK_HOME" ] || [ ! -x "$FLINK_HOME/bin/start-cluster.sh" ]; then
  echo "Flink not found. Run install-flink-local.sh <version> in $SCRIPT_DIR or set FLINK_HOME." >&2
  exit 1
fi
export FLINK_HOME
export PATH="$PATH:$FLINK_HOME/bin"

# lib/ holds the Hive connector jar, whose delegation token provider needs Hadoop classes at
# JobManager startup (else: NoClassDefFoundError org.apache.hadoop.conf.Configuration).
# Use the Hadoop from install-hadoop-local.sh unless HADOOP_CLASSPATH is already set.
if [ -z "${HADOOP_CLASSPATH:-}" ]; then
  HADOOP_HOME="${HADOOP_HOME:-$(ls -d "$SCRIPT_DIR"/hadoop-[0-9]* 2>/dev/null | sort -V | tail -n 1 || true)}"
  if [ -n "$HADOOP_HOME" ] && [ -x "$HADOOP_HOME/bin/hadoop" ]; then
    export HADOOP_HOME
    HADOOP_CLASSPATH="$("$HADOOP_HOME/bin/hadoop" classpath)"
    export HADOOP_CLASSPATH
  else
    echo "WARN: HADOOP_CLASSPATH not set and no hadoop-* in $SCRIPT_DIR (run install-hadoop-local.sh <version>); the JobManager may fail to start." >&2
  fi
fi

wait_for() { # name url
  echo "Waiting for $1 at $2 ..."
  for ((i = 1; i <= WAIT_SECONDS; i++)); do
    if curl -sf "$2" > /dev/null; then
      echo "$1 is up."
      return 0
    fi
    sleep 1
  done
  echo "$1 did not start within ${WAIT_SECONDS}s. Check logs in $FLINK_HOME/log/ (flink-*-standalonesession-*.log, sql-gateway-*.log)." >&2
  return 1
}

start() {
  echo "Using FLINK_HOME=$FLINK_HOME"
  # start-cluster.sh starts the JobManager and one TaskManager per entry in conf/workers (default: localhost)
  "$FLINK_HOME/bin/start-cluster.sh"
  wait_for "Flink JobManager" "http://localhost:$JM_REST_PORT/overview"

  "$FLINK_HOME/bin/sql-gateway.sh" start \
    -Dsql-gateway.endpoint.rest.address=localhost \
    -Dsql-gateway.endpoint.rest.port="$SQL_GATEWAY_PORT"
  wait_for "Flink SQL Gateway" "http://localhost:$SQL_GATEWAY_PORT/v1/info"

  echo "Flink UI:        http://localhost:$JM_REST_PORT"
  echo "SQL Gateway:     http://localhost:$SQL_GATEWAY_PORT"
  echo "SQL client:      $FLINK_HOME/bin/sql-client.sh gateway --endpoint http://localhost:$SQL_GATEWAY_PORT"
}

stop() {
  "$FLINK_HOME/bin/sql-gateway.sh" stop || true
  "$FLINK_HOME/bin/stop-cluster.sh" || true
}

status() {
  curl -sf "http://localhost:$JM_REST_PORT/overview" > /dev/null \
    && echo "JobManager: up" || echo "JobManager: down"
  curl -sf "http://localhost:$SQL_GATEWAY_PORT/v1/info" > /dev/null \
    && echo "SQL Gateway: up" || echo "SQL Gateway: down"
}

case "$ACTION" in
  start)  start ;;
  stop)   stop ;;
  status) status ;;
  *) echo "Usage: $0 [start|stop|status] [flink-version]" >&2; exit 2 ;;
esac
