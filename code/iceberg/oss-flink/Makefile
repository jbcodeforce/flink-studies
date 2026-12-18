# Iceberg + Polaris + Flink SQL, no Spark.
# Typical run: make up setup ingest aggregate validate down
# RUNTIME=compose (Docker Compose, Linux/Windows) or container (Apple `container` CLI, macOS); default by OS.
RUNTIME ?= $(if $(and $(filter Darwin,$(shell uname)),$(shell command -v container 2>/dev/null)),container,compose)
OUT     := output

# `docker compose` plugin if present, else standalone docker-compose (e.g. Homebrew + Colima).
COMPOSE ?= $(if $(shell docker compose version 2>/dev/null),docker compose,docker-compose)
ifeq ($(RUNTIME),compose)
EXEC := $(COMPOSE) exec -T jobmanager
else
EXEC := container exec jobmanager
endif
SQLC = $(EXEC) /opt/flink/bin/sql-client.sh embedded -i /opt/output/init_session.sql
RENDER = python3 render.py $(OUT)

SRC_DDL := ddl.src_customers ddl.src_drivers ddl.src_car_rides
# Stage 1: dimensions, fact and enriched join (4 jobs). Stage 2: aggregates read back from Iceberg (2 jobs).
INGEST    := $(SRC_DDL) ddl.dim_customers ddl.dim_drivers ddl.fact_rides ddl.dim_enriched_rides \
             dml.dim_customers dml.dim_drivers dml.fact_rides dml.dim_enriched_rides
AGGREGATE := ddl.agg_driver_stats ddl.agg_customer_stats dml.agg_driver_stats dml.agg_customer_stats

.PHONY: up down setup ingest wait-ingest aggregate validate sql clean reset

up:
ifeq ($(RUNTIME),compose)
	@mkdir -p $(OUT); test -f .env || cp .env.example .env
	$(COMPOSE) up --build -d
	@printf 'S3_ENDPOINT=http://object-store:9000\nPOLARIS_URI=http://polaris:8181\n' > $(OUT)/endpoints.env
	@printf "waiting for Polaris and Flink"; \
	for i in $$(seq 1 90); do curl -sf localhost:8182/q/health/ready >/dev/null && curl -sf localhost:8081/overview >/dev/null && { echo " ok"; exit 0; }; printf "."; sleep 2; done; echo " not ready"; exit 1
else
	./start-containers.sh up
endif

down:
ifeq ($(RUNTIME),compose)
	$(COMPOSE) down -v
else
	./start-containers.sh down
endif

# Polaris keeps its state in memory: run this after every `up`.
setup:
	python3 lab.py setup

ingest:
	@$(RENDER) init_session $(INGEST)
	@cd $(OUT) && cat $(addsuffix .sql,$(INGEST)) > run1.sql
	$(SQLC) -f /opt/output/run1.sql | tee $(OUT)/run1.log

wait-ingest:
	python3 lab.py wait-finished 4

aggregate:
	@$(RENDER) init_session $(AGGREGATE)
	@cd $(OUT) && cat $(addsuffix .sql,$(AGGREGATE)) > run2.sql
	$(SQLC) -f /opt/output/run2.sql | tee $(OUT)/run2.log

# Checks the tables against the bounded sources, retrying until the aggregate jobs caught up (each attempt is ~20 s),
# then a time-travel read of the first snapshot, then the Polaris REST and bucket checks. Cancels the aggregate jobs at the end.
CHECKS := 11
ATTEMPTS ?= 12
validate:
	@RATE=1000000 $(RENDER) init_session $(SRC_DDL) tests/validate
	@cd $(OUT) && cat ddl.src_customers.sql ddl.src_drivers.sql ddl.src_car_rides.sql tests/validate.sql > validate_run.sql
	@ok=0; for i in $$(seq 1 $(ATTEMPTS)); do \
	  $(SQLC) -f /opt/output/validate_run.sql > $(OUT)/validate.out 2>&1; \
	  p=$$(grep -E -c '\| +PASS +\|' $(OUT)/validate.out); f=$$(grep -E -c '\| +FAIL +\|' $(OUT)/validate.out); \
	  echo "attempt $$i: $$p PASS, $$f FAIL"; \
	  [ $$p -eq $(CHECKS) ] && [ $$f -eq 0 ] && { ok=1; break; }; sleep 10; done; \
	grep -E '\| +(PASS|FAIL) +\|' $(OUT)/validate.out | sed 's/ *| */|/g'; [ $$ok -eq 1 ] || { echo "validation FAILED"; exit 1; }
	@$(RENDER) tests/snapshot_id
	@id=$$($(SQLC) -f /opt/output/tests/snapshot_id.sql | awk -F'|' '$$2 ~ /SNAPSHOT/ {gsub(/ /,"",$$3); print $$3}' | head -1); \
	test -n "$$id" || { echo "no snapshot id"; exit 1; }; \
	SNAPSHOT_ID=$$id $(RENDER) tests/time_travel; \
	$(SQLC) -f /opt/output/tests/time_travel.sql | grep -E '\| +(PASS|FAIL) +\|' | tee $(OUT)/time_travel.out | grep -E -q '\| +PASS +\|' \
	  && echo "PASS time travel to snapshot $$id" || { cat $(OUT)/time_travel.out; echo "time travel FAILED"; exit 1; }
	python3 lab.py check
	python3 lab.py cancel-running
	@echo "VALID"

# Interactive SQL client on the Polaris catalog.
sql:
	$(subst exec -T,exec -it,$(EXEC)) /opt/flink/bin/sql-client.sh embedded -i /opt/output/init_session.sql

clean:
	rm -rf $(OUT)

# Containers removed and generated files deleted.
reset: down clean
