# Historical + fresh mix on Apache Flink OSS.
#   job1: Kafka -> Iceberg upsert aggregate;  stop;  snapshot;  job2: pinned snapshot + Kafka from stored offsets.
# Typical run: make jars start kafka-up produce job1 wait-commit cancel snapshot job2 stop-producer validate
OSS_PATH    := $(abspath ../../../../deployment/product-tar)
FLINK_HOME  ?= $(lastword $(sort $(wildcard $(OSS_PATH)/flink-[0-9]*)))
HADOOP_HOME ?= $(lastword $(sort $(wildcard $(OSS_PATH)/hadoop-[0-9]*)))
OUT         := $(CURDIR)/output
WAREHOUSE   := $(OUT)/warehouse
JM          ?= http://localhost:8081



.PHONY: start stop  clean

start:
	$(OSS_PATH)/start_flink_oss.sh start
# Stops the cluster, then makes sure no JobManager, TaskManager or SQL Gateway of this Flink install
# survives (a stale pid file leaves orphans): TERM the leftovers, KILL after 10 s, fail if any remain.
FLINK_PROCS = pgrep -f '$(FLINK_HOME).*(TaskManagerRunner|StandaloneSessionClusterEntrypoint|SqlGateway)'
stop:
	-$(OSS_PATH)/start_flink_oss.sh stop
	@pids=$$($(FLINK_PROCS)); [ -z "$$pids" ] || { echo "leftover Flink processes: $$pids, sending TERM"; kill -TERM $$pids; }
	@for i in $$(seq 1 10); do $(FLINK_PROCS) > /dev/null || break; sleep 1; done
	@pids=$$($(FLINK_PROCS)); [ -z "$$pids" ] || { echo "still alive: $$pids, sending KILL"; kill -KILL $$pids; sleep 1; }
	@if $(FLINK_PROCS) > /dev/null; then echo "Flink processes remain"; exit 1; else echo "no Flink process left"; fi

# Interactive SQL client on the Polaris catalog.
sql:
	$(FLINK_HOME)/bin/sql-client.sh gateway --endpoint http://localhost:8084 -i ./init_session.sql

first_uc:
	$(FLINK_HOME)/bin/sql-client.sh gateway --endpoint http://localhost:8084 -i ./init_session.sql -f ./first_use_case.sql

clean:
	rm -rf $(OUT)
