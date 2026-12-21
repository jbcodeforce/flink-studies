# Employees per department on Confluent Platform for Flink (CMF) in Colima Kubernetes,
# as a FlinkApplication that runs first_use_case.sql with the SQL runner.
# Typical run: make volume image env deploy wait validate    (CMF port-forward must be running, see README)
KCTX        ?= colima-j9r
NS          ?= confluent
ENV_NAME    ?= basic-sql-env
APP_NAME    ?= e000-employees-count
CMF_URL     ?= http://localhost:8084
IMAGE       ?= flink-sql-runner-basic:1.0.0
RUNNER_DIR  := $(abspath ../../../flink-java/sql-runner)
DATA_DIR    := $(abspath ../data)
K           := kubectl --context $(KCTX)
API         := $(CMF_URL)/cmf/api/v1/environments/$(ENV_NAME)
JSON        := -H 'Content-Type: application/json'

.PHONY: help check-context jar image volume env deploy wait status logs validate undeploy clean

help:
	@grep -E '^[a-z-]+:.*##' $(MAKEFILE_LIST) | awk 'BEGIN {FS = ":.*## "} {printf "  %-10s %s\n", $$1, $$2}'

check-context:
	@$(K) get nodes > /dev/null || { echo "cluster '$(KCTX)' not reachable: start it (deployment/k8s/start_colima.sh) and install CMF"; exit 1; }

jar: ## Build the SQL runner jar
	cd $(RUNNER_DIR) && mvn -q clean package -DskipTests
	mkdir -p build && cp $(RUNNER_DIR)/target/flink-sql-quarkus-*.jar build/sql-runner.jar

# Built with the docker of the Colima profile, so k3s finds it without a registry (imagePullPolicy: Never).
image: jar ## Build the Flink image with the runner and the SQL script
	docker --context $(KCTX) build -t $(IMAGE) .

volume: check-context ## Create the hostPath PV and PVC that expose ../data as /data
	@[ -d "$(DATA_DIR)" ] || { echo "$(DATA_DIR) missing"; exit 1; }
	sed 's#DATA_DIR#$(DATA_DIR)#' k8s/data-volume.yaml | $(K) apply -f -

env: ## Create the CMF Environment if it does not exist
	@curl -sf $(API) > /dev/null && echo "environment $(ENV_NAME) exists" || \
	  curl -sS --fail-with-body -X POST $(JSON) $(CMF_URL)/cmf/api/v1/environments -d @k8s/environment.json

deploy: ## Submit the FlinkApplication to CMF
	curl -sS --fail-with-body -X POST $(JSON) $(API)/applications -d @k8s/flinkapplication.json | jq -c '.metadata.name'

# The job is a bounded batch job: it is done when the job state is FINISHED.
wait: ## Wait until the job is FINISHED (fails on FAILED or after 5 minutes)
	@for i in $$(seq 1 60); do \
	  s=$$(curl -sf $(API)/applications/$(APP_NAME) | jq -r '.status.jobStatus.state // "PENDING"'); \
	  echo "job state: $$s"; \
	  [ "$$s" = FINISHED ] && exit 0; [ "$$s" = FAILED ] && exit 1; sleep 5; done; echo timeout; exit 1

status: ## Show the application status
	@curl -sf $(API)/applications/$(APP_NAME) | jq .status

logs: ## JobManager logs of the application
	$(K) logs -n $(NS) -l app=$(APP_NAME),component=jobmanager --tail=200

validate: ## Check ../data/dept_count: 101->5, 102->5, 103->4, 104->1
	@mkdir -p build
	@cat $(DATA_DIR)/dept_count/* 2>/dev/null | tr -d ' ' | awk -F, '{c[$$1]+=$$2} END {for (d in c) print d","c[d]}' | sort > build/actual.csv
	@printf '101,5\n102,5\n103,4\n104,1\n' | diff - build/actual.csv && echo "PASS: department counts match"

undeploy: ## Delete the FlinkApplication
	-curl -s -X DELETE $(API)/applications/$(APP_NAME) -o /dev/null -w "delete application: %{http_code}\n"

clean: undeploy ## Remove the application, the volume objects and build/ (the data stays)
	-$(K) delete -f k8s/data-volume.yaml --ignore-not-found
	rm -rf build
