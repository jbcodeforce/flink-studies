# Historical + fresh mix on Apache Flink OSS.
#   job1: Kafka -> Iceberg upsert aggregate;  stop;  snapshot;  job2: pinned snapshot + Kafka from stored offsets.
# Typical run: make jars start kafka-up produce job1 wait-commit cancel snapshot job2 stop-producer validate
OSS_PATH    := $(abspath ../../../../../deployment/product-tar)
FLINK_HOME  ?= $(lastword $(sort $(wildcard $(OSS_PATH)/flink-[0-9]*)))
HADOOP_HOME ?= $(lastword $(sort $(wildcard $(OSS_PATH)/hadoop-[0-9]*)))
KAFKA_HOME  ?= $(lastword $(sort $(wildcard $(OSS_PATH)/kafka_*)))
KAFKA_CONNECTOR_VERSION ?= 5.1.0-2.3
OUT         := $(CURDIR)/output
WAREHOUSE   := $(OUT)/warehouse
TOPIC       ?= usage_events
JM          ?= http://localhost:8081

# Broker settings are shared with the producer through cm_py_lib/config.py.
export KAFKA_BOOTSTRAP_SERVERS ?= localhost:9092
export KAFKA_REPLICATION_FACTOR ?= 1
export KAFKA_PARTITIONS ?= 3
export KAFKA_TOPIC := $(TOPIC)
# The local broker is PLAINTEXT: blank any Confluent Cloud credentials inherited from the shell or a .env
# (config.py does not override variables that are already set).
export KAFKA_API_KEY :=
export KAFKA_API_SECRET :=
export KAFKA_SECURITY_PROTOCOL := PLAINTEXT

EARLIEST := 'scan.startup.mode' = 'earliest-offset'
SQLC      = HADOOP_CLASSPATH=$$($(HADOOP_HOME)/bin/hadoop classpath) $(FLINK_HOME)/bin/sql-client.sh embedded -i $(OUT)/init_session.sql
PRODUCERS := $(abspath ../producers)

.PHONY: jars start stop kafka-up kafka-down produce consume check-topic stop-producer job1 wait-commit cancel snapshot job2 validate clean

# One-time: Kafka connector for the shared Flink distribution (restart the cluster afterwards).
jars:
	@test -f $(FLINK_HOME)/lib/flink-sql-connector-kafka-$(KAFKA_CONNECTOR_VERSION).jar || \
	  curl -fL -o $(FLINK_HOME)/lib/flink-sql-connector-kafka-$(KAFKA_CONNECTOR_VERSION).jar \
	  https://repo1.maven.org/maven2/org/apache/flink/flink-sql-connector-kafka/$(KAFKA_CONNECTOR_VERSION)/flink-sql-connector-kafka-$(KAFKA_CONNECTOR_VERSION).jar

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

kafka-up:
	@if lsof -nP -iTCP:9092 -sTCP:LISTEN >/dev/null 2>&1; then echo "Kafka already up"; else \
	  cd $(KAFKA_HOME) && \
	  { test -f /tmp/kraft-combined-logs/meta.properties || bin/kafka-storage.sh format --standalone -t $$(bin/kafka-storage.sh random-uuid) -c config/server.properties; } && \
	  bin/kafka-server-start.sh -daemon config/server.properties && sleep 8 && echo "Kafka started"; fi
kafka-down:
	-$(KAFKA_HOME)/bin/kafka-server-stop.sh

produce:
	@mkdir -p $(OUT)
	cd $(PRODUCERS) && uv sync -q
	(cd $(PRODUCERS) && exec .venv/bin/python produce_usage_events_local.py --topic $(TOPIC) --ledger $(OUT)/ledger.json) \
	  > $(OUT)/producer.log 2>&1 & echo $$! > $(OUT)/producer.pid
	@sleep 3; tail -2 $(OUT)/producer.log

# Read the topic: key, partition, offset and value. Stops after MAX messages or after IDLE_MS without
# one, so it never blocks. Examples: make consume | make consume MAX=5 FROM=latest | make consume PARTITION=1 MAX=50
# A console consumer without --group uses a throwaway group, so it never touches the Flink job's offsets.
MAX    ?= 20
IDLE_MS ?= 10000
FROM   ?= earliest
PARTITION ?=
consume: check-topic
	$(KAFKA_HOME)/bin/kafka-console-consumer.sh --bootstrap-server $(KAFKA_BOOTSTRAP_SERVERS) --topic $(TOPIC) \
	  $(if $(PARTITION),--partition $(PARTITION) --offset $(FROM),$(if $(filter earliest,$(FROM)),--from-beginning,)) \
	  --max-messages $(MAX) --timeout-ms $(IDLE_MS) \
	  --formatter-property print.key=true --formatter-property print.partition=true --formatter-property print.offset=true \
	  --formatter-property key.separator=' | '

# SIGTERM: the producer flushes and writes the ledger.
stop-producer:
	@kill -TERM $$(cat $(OUT)/producer.pid) && while kill -0 $$(cat $(OUT)/producer.pid) 2>/dev/null; do sleep 0.5; done; cat $(OUT)/ledger.json

# The broker auto-creates a missing topic with 1 partition (num.partitions=1) when any client, even a
# console consumer, reads it before the producer created it with KAFKA_PARTITIONS. Fail instead of
# silently running the per-partition offset logic on a single partition.
check-topic:
	@n=$$($(KTOPICS) --describe --topic $(TOPIC) 2>/dev/null | grep -o 'PartitionCount: [0-9]*' | awk '{print $$2}'); \
	[ "$$n" = "$(KAFKA_PARTITIONS)" ] || { echo "topic $(TOPIC) has '$$n' partitions, expected $(KAFKA_PARTITIONS): run make produce first, or make reset if it was auto-created"; exit 1; }

job1: check-topic
	@mkdir -p $(OUT)
	@KAFKA_STARTUP="$(EARLIEST)" WAREHOUSE=$(WAREHOUSE) BOOTSTRAP=$(KAFKA_BOOTSTRAP_SERVERS) TOPIC=$(TOPIC) python3 render.py $(OUT) \
	  init_session ddl.usage_events ddl.user_usage_summary dml.build_usage
	@cat $(OUT)/ddl.usage_events.sql $(OUT)/ddl.user_usage_summary.sql $(OUT)/dml.build_usage.sql > $(OUT)/run1.sql
	$(SQLC) -f $(OUT)/run1.sql | tee $(OUT)/job1.log
	@grep -o 'Job ID: [0-9a-f]*' $(OUT)/job1.log | awk '{print $$3}' > $(OUT)/job.id; echo "job1 = $$(cat $(OUT)/job.id)"

# An Iceberg commit happens on a checkpoint; wait until the table has a snapshot with data.
wait-commit:
	@for i in $$(seq 1 30); do \
	  n=$$(find $(WAREHOUSE)/usage/user_usage_summary/data -name '*.parquet' 2>/dev/null | wc -l); \
	  v=$$(cat $(WAREHOUSE)/usage/user_usage_summary/metadata/version-hint.text 2>/dev/null || echo 0); \
	  [ $$n -gt 0 ] && [ $$v -ge 2 ] && echo "committed (metadata v$$v)" && exit 0; sleep 2; done; echo "no commit yet"; exit 1

# Any cancel is safe: offsets live in the committed snapshot, not in the job.
# Cancelling frees the job's slot but leaves the standalone TaskManager process running (use `make stop`
# to end it). Waits until the job is terminal and every slot is free again, and fails otherwise.
JOB ?= $(shell cat $(OUT)/job.id 2>/dev/null)
cancel:
	@test -n "$(JOB)" || { echo "no job id (output/job.id)"; exit 1; }
	@curl -s -X PATCH "$(JM)/jobs/$(JOB)?mode=cancel" > /dev/null; \
	for i in $$(seq 1 30); do \
	  state=$$(curl -s $(JM)/jobs/$(JOB) | python3 -c "import json,sys; print(json.load(sys.stdin).get('state','UNKNOWN'))"); \
	  free=$$(curl -s $(JM)/overview | python3 -c "import json,sys; d=json.load(sys.stdin); print(d['slots-available'] == d['slots-total'])"); \
	  case $$state in CANCELED|FAILED|FINISHED) [ "$$free" = "True" ] && { echo "job $(JOB): $$state, all slots free"; exit 0; };; esac; \
	  sleep 1; done; echo "job $(JOB) still $$state, slots free: $$free"; exit 1

snapshot:
	@KAFKA_STARTUP="$(EARLIEST)" WAREHOUSE=$(WAREHOUSE) BOOTSTRAP=$(KAFKA_BOOTSTRAP_SERVERS) TOPIC=$(TOPIC) python3 render.py $(OUT) init_session snapshot_id
	@id=$$($(SQLC) -f $(OUT)/snapshot_id.sql | awk -F'|' '/^\|/ {gsub(/ /,"",$$2); if ($$2 ~ /^[0-9]+$$/) print $$2}' | head -1); \
	test -n "$$id" || { echo "no snapshot found"; exit 1; }; \
	SNAPSHOT_ID=$$id KAFKA_STARTUP="$(EARLIEST)" WAREHOUSE=$(WAREHOUSE) BOOTSTRAP=$(KAFKA_BOOTSTRAP_SERVERS) TOPIC=$(TOPIC) python3 render.py $(OUT) snapshot_offsets; \
	offsets=$$($(SQLC) -f $(OUT)/snapshot_offsets.sql | awk -F'|' '$$2 ~ /OFFSET/ {gsub(/ /,"",$$3); gsub(/ /,"",$$4); printf "%spartition:%s,offset:%s", sep, $$3, $$4; sep=";"}'); \
	test -n "$$offsets" || { echo "no offsets found"; exit 1; }; \
	printf 'SNAPSHOT_ID=%s\nOFFSETS=%s\n' "$$id" "$$offsets" > $(OUT)/resume.env; cat $(OUT)/resume.env

job2:
	@. $(OUT)/resume.env; \
	SNAPSHOT_ID=$$SNAPSHOT_ID KAFKA_STARTUP="'scan.startup.mode' = 'specific-offsets', 'scan.startup.specific-offsets' = '$$OFFSETS'" \
	  WAREHOUSE=$(WAREHOUSE) BOOTSTRAP=$(KAFKA_BOOTSTRAP_SERVERS) TOPIC=$(TOPIC) python3 render.py $(OUT) \
	  init_session ddl.usage_events ddl.user_usage_summary dml.resume_usage
	@cat $(OUT)/ddl.usage_events.sql $(OUT)/ddl.user_usage_summary.sql $(OUT)/dml.resume_usage.sql > $(OUT)/run2.sql
	$(SQLC) -f $(OUT)/run2.sql | tee $(OUT)/job2.log
	@grep -o 'Job ID: [0-9a-f]*' $(OUT)/job2.log | awk '{print $$3}' > $(OUT)/job.id; echo "job2 = $$(cat $(OUT)/job.id)"

# Run after stop-producer. The local TaskManager has one slot, held by the running job, so the batch
# read needs the job stopped first: wait for consumer-group lag 0, let two more checkpoints commit
# (SETTLE seconds), cancel the job, then compare the table with the producer ledger.
SETTLE ?= 12
GROUP  := historical-fresh-mix-oss
validate:
	@KAFKA_STARTUP="$(EARLIEST)" WAREHOUSE=$(WAREHOUSE) BOOTSTRAP=$(KAFKA_BOOTSTRAP_SERVERS) TOPIC=$(TOPIC) python3 render.py $(OUT) init_session validate
	@for i in $$(seq 1 60); do \
	  lag=$$($(KAFKA_HOME)/bin/kafka-consumer-groups.sh --bootstrap-server $(KAFKA_BOOTSTRAP_SERVERS) --describe --group $(GROUP) 2>/dev/null | awk '$$6 ~ /^[0-9]+$$/ {s+=$$6; n++} END {print (n ? s : "none")}'); \
	  [ "$$lag" = "0" ] && break; echo "consumer lag: $$lag"; sleep 2; done; [ "$$lag" = "0" ]
	@echo "lag 0, waiting $(SETTLE)s for the last checkpoints"; sleep $(SETTLE)
	@$(MAKE) --no-print-directory cancel
	$(SQLC) -f $(OUT)/validate.sql > $(OUT)/validate.out
	python3 check_ledger.py $(OUT)/validate.out $(OUT)/ledger.json

clean:
	rm -rf $(OUT)

# Back to a state where the whole run can start over: producer and Flink stopped, topic and consumer
# group deleted, output/ (warehouse, ledger) removed. Kafka itself is left running. Ends with checks
# and fails if any of them does not hold.
KTOPICS = $(KAFKA_HOME)/bin/kafka-topics.sh --bootstrap-server $(KAFKA_BOOTSTRAP_SERVERS)
reset:
	@pids=$$(pgrep -f produce_usage_events_local || true); [ -z "$$pids" ] || { echo "stopping producer $$pids"; kill -TERM $$pids; sleep 2; }
	@$(MAKE) --no-print-directory stop
	@$(MAKE) --no-print-directory kafka-up
	@$(KTOPICS) --delete --topic $(TOPIC) 2>/dev/null; \
	$(KAFKA_HOME)/bin/kafka-consumer-groups.sh --bootstrap-server $(KAFKA_BOOTSTRAP_SERVERS) --delete --group $(GROUP) >/dev/null 2>&1; true
	@$(MAKE) --no-print-directory clean
	@echo "--- checks"; ok=0; \
	if $(FLINK_PROCS) >/dev/null || pgrep -f SqlClient >/dev/null; then echo "FAIL: Flink or SQL client process alive"; ok=1; else echo "ok: no Flink or SQL client process"; fi; \
	if pgrep -f produce_usage_events_local >/dev/null; then echo "FAIL: producer alive"; ok=1; else echo "ok: producer stopped"; fi; \
	if lsof -nP -iTCP:8081 -iTCP:8084 -iTCP:6123 -sTCP:LISTEN >/dev/null 2>&1; then echo "FAIL: a Flink port is still listening"; ok=1; else echo "ok: ports 8081, 8084, 6123 free"; fi; \
	if [ -e $(OUT) ]; then echo "FAIL: output/ still exists"; ok=1; else echo "ok: output/ removed"; fi; \
	for i in $$(seq 1 30); do $(KTOPICS) --list 2>/dev/null | grep -qx $(TOPIC) || break; sleep 1; done; \
	if $(KTOPICS) --list 2>/dev/null | grep -qx $(TOPIC); then echo "FAIL: topic $(TOPIC) still exists"; ok=1; else echo "ok: topic $(TOPIC) deleted"; fi; \
	if ls -d /tmp/kraft-combined-logs/$(TOPIC)-* >/dev/null 2>&1; then echo "note: topic dirs still on disk (Kafka removes them asynchronously)"; fi; \
	[ $$ok -eq 0 ] && echo "CLEAN" || { echo "NOT CLEAN"; exit 1; }
