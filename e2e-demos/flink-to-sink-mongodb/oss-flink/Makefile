COMPOSE  := docker compose
CONTAINER := container
# Path inside the container
JOB_JAR  := /jobs/mongo-sink-job.jar
MONGO_DB := shop

.PHONY: help build up submit verify cancel down container-up container-submit container-verify perf perf-container

help:
	@echo "make build   - build the shaded Table API job jar"
	@echo "make up      - start Flink (jobmanager, taskmanager) and MongoDB"
	@echo "make submit  - submit the job to the Flink session cluster"
	@echo "make verify  - show counts and sample documents from MongoDB"
	@echo "make cancel  - cancel running Flink jobs"
	@echo "make down    - stop everything and remove the MongoDB volume"
	@echo ""
	@echo "Apple 'container' CLI equivalents (./start-containers.sh --stop to tear down):"
	@echo "make container-up     - start Flink and MongoDB with the container CLI"
	@echo "make container-submit - submit the job to the Flink session cluster"
	@echo "make container-verify - show counts and sample documents from MongoDB"
	@echo ""
	@echo "Performance (needs the stack up and the jar built, see README 'Performance'):"
	@echo "make perf-container   - throughput + latency sweep with the container CLI"
	@echo "make perf             - same with docker compose"
	@echo "  tune with RATES=\"100 1000\" DURATION=60 WARMUP=20 PARALLELISM=1 FLUSH_ROWS=100 FLUSH_INTERVAL=2s"

.env:
	cp .env.example .env
	@echo "Created .env from .env.example: edit MONGO_PASSWORD"

build:
	mvn -q -DskipTests -f table-api-java/pom.xml package

up: .env
	$(COMPOSE) up -d
	@echo "Flink UI: http://localhost:8081"

submit:
	$(COMPOSE) exec jobmanager flink run -d $(JOB_JAR)

verify:
	@set -a; . ./.env; set +a; \
	$(COMPOSE) exec mongo mongosh --quiet -u "$$MONGO_USER" -p "$$MONGO_PASSWORD" --authenticationDatabase admin $(MONGO_DB) --eval '\
	  print("orders_raw count: " + db.orders_raw.countDocuments()); \
	  print("customer_totals count: " + db.customer_totals.countDocuments()); \
	  printjson(db.customer_totals.find().sort({_id: 1}).limit(5).toArray());'

cancel:
	$(COMPOSE) exec jobmanager bash -c 'for j in $$(flink list -r | grep -oE "[0-9a-f]{32}"); do flink cancel $$j; done'

down:
	$(COMPOSE) down -v

container-up:
	./start-containers.sh
	@echo "Flink UI: http://localhost:8081"

container-submit:
	$(CONTAINER) exec jobmanager flink run -d $(JOB_JAR)

container-verify:
	@set -a; . ./.env; set +a; \
	$(CONTAINER) exec mongo mongosh --quiet -u "$$MONGO_USER" -p "$$MONGO_PASSWORD" --authenticationDatabase admin $(MONGO_DB) --eval '\
	  print("orders_raw count: " + db.orders_raw.countDocuments()); \
	  print("customer_totals count: " + db.customer_totals.countDocuments()); \
	  printjson(db.customer_totals.find().sort({_id: 1}).limit(5).toArray());'

container-down:
	./start-containers.sh --stop
perf-container:
	@RUNTIME=container ./perf/perf.sh

perf:
	@RUNTIME=compose ./perf/perf.sh
