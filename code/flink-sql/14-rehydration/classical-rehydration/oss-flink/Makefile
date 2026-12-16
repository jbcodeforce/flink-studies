# Iceberg upsert sink on a local Apache Flink OSS cluster.
OSS_PATH   := $(abspath ../../../../../deployment/product-tar)
FLINK_HOME ?= $(lastword $(sort $(wildcard $(OSS_PATH)/flink-[0-9]*)))
HADOOP_HOME ?= $(lastword $(sort $(wildcard $(OSS_PATH)/hadoop-[0-9]*)))
EVENTS_CSV ?= $(abspath ../../data/usage_events.csv)
WAREHOUSE  := $(CURDIR)/output/warehouse
OUT        := $(CURDIR)/output
SQLC        = HADOOP_CLASSPATH=$$($(HADOOP_HOME)/bin/hadoop classpath) $(FLINK_HOME)/bin/sql-client.sh embedded

.PHONY: start stop render run replay validate clean
start:
	$(OSS_PATH)/start_flink_oss.sh start
stop:
	$(OSS_PATH)/start_flink_oss.sh stop

# Render ${WAREHOUSE} and ${EVENTS_CSV} placeholders into output/.
render:
	@mkdir -p $(OUT)
	@for f in init_session ddl.usage_events ddl.user_usage_summary dml.rehydrate_usage; do \
	  sed -e 's|$${WAREHOUSE}|$(WAREHOUSE)|g' -e 's|$${EVENTS_CSV}|$(EVENTS_CSV)|g' $$f.sql > $(OUT)/$$f.sql; done
	@cat $(OUT)/ddl.usage_events.sql $(OUT)/ddl.user_usage_summary.sql $(OUT)/dml.rehydrate_usage.sql > $(OUT)/run.sql

# Rehydrate: dedup + aggregate the CSV log, upsert into the Iceberg table.
run: render
	$(SQLC) -i $(OUT)/init_session.sql -f $(OUT)/run.sql

replay:
	$(MAKE) run EVENTS_CSV=$(abspath ../../data/usage_events_replay.csv)

validate: render
	$(SQLC) -i $(OUT)/init_session.sql -f validate.sql

clean:
	rm -rf $(OUT)
