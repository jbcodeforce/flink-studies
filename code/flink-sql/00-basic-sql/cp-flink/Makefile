# Employees per department on Confluent Platform for Flink (CMF) in Colima Kubernetes, as CMF Statements.
# Typical run: make volume env pool deploy validate    (CMF port-forward must be running, see README)
KCTX        ?= colima-j9r
CMF_URL     ?= http://localhost:8084
ENV_NAME    ?= basic-sql-env
POOL        ?= pool1
CATALOG     ?= dev-catalog
DATABASE    ?= kafka-db
POOL_SPEC   ?= ../../../../deployment/k8s/cmf/compute_pool.json
DATA_DIR    := $(abspath ../data)
K           := kubectl --context $(KCTX)
API         := $(CMF_URL)/cmf/api/v1/environments/$(ENV_NAME)
# Statement name = e000- + file name (dots and underscores become dashes); the prefix keeps names unique across Studies.

.PHONY: help volume env pool specs deploy status validate undeploy clean

help:
	@grep -E '^[a-z-]+:.*##' $(MAKEFILE_LIST) | awk 'BEGIN {FS = ":.*## "} {printf "  %-10s %s\n", $$1, $$2}'

volume: ## Create the hostPath PV and PVC that expose ../data as /data
	@$(K) get nodes > /dev/null || { echo "cluster '$(KCTX)' not reachable"; exit 1; }
	sed 's#DATA_DIR#$(DATA_DIR)#' k8s/data-volume.yaml | $(K) apply -f -

env: ## Create the CMF Environment (its pod template mounts the volume at /data)
	@curl -sf $(API) > /dev/null && echo "environment $(ENV_NAME) exists" || \
	  curl -sf -X POST -H 'Content-Type: application/json' $(CMF_URL)/cmf/api/v1/environments -d @k8s/environment.json

pool: ## Create the compute pool in the Environment
	@curl -sf $(API)/compute-pools/$(POOL) > /dev/null && echo "pool $(POOL) exists" || \
	  curl -sf -X POST -H 'Content-Type: application/json' $(API)/compute-pools -d @$(POOL_SPEC)

specs: ## Generate build/<statement>.json from the SQL files and k8s/statement.json
	@mkdir -p build
	@for f in $(STATEMENTS); do \
	  n=$$(echo e000-$$f | tr '._' '--'); \
	  jq --arg n "$$n" --rawfile sql $$f.sql --arg c $(CATALOG) --arg d $(DATABASE) --arg p $(POOL) \
	    '.metadata.name=$$n | .spec.statement=($$sql|rtrimstr("\n")) | .spec.properties["sql.current-catalog"]=$$c | .spec.properties["sql.current-database"]=$$d | .spec.computePoolName=$$p' \
	    k8s/statement.json > build/$$f.json; done

# DDL first, then the INSERT; each statement must COMPLETE before the next one is submitted.
deploy: specs ## Submit the statements in order and wait for each one
	@for f in $(STATEMENTS); do \
	  n=$$(echo e000-$$f | tr '._' '--'); \
	  echo "submit $$n"; \
	  curl -sf -X POST -H 'Content-Type: application/json' $(API)/statements -d @build/$$f.json > /dev/null || { echo "submit failed"; exit 1; }; \
	  for i in $$(seq 1 60); do \
	    p=$$(curl -sf $(API)/statements/$$n | jq -r '.status.phase'); echo "  $$p"; \
	    case $$p in COMPLETED) break;; FAILED|STOPPED) curl -s $(API)/statements/$$n | jq .status; exit 1;; esac; sleep 3; done; \
	  [ "$$p" = COMPLETED ] || { echo "timeout waiting for $$n"; exit 1; }; done

status: ## Phase of every statement
	@for f in $(STATEMENTS); do n=$$(echo e000-$$f | tr '._' '--'); \
	  echo "$$n: $$(curl -sf $(API)/statements/$$n | jq -r '.status.phase // "absent"')"; done

validate: ## Check ../data/dept_count: 101->5, 102->5, 103->4, 104->1
	@mkdir -p build
	@cat $(DATA_DIR)/dept_count/* 2>/dev/null | tr -d ' ' | awk -F, '{c[$$1]+=$$2} END {for (d in c) print d","c[d]}' | sort > build/actual.csv
	@printf '101,5\n102,5\n103,4\n104,1\n' | diff - build/actual.csv && echo "PASS: department counts match"

undeploy: ## Delete the statements (reverse order); the tables stay in the catalog until dropped
	-@for f in dml.department_counts ddl.department_counts ddl.employees; do n=$$(echo e000-$$f | tr '._' '--'); \
	  curl -s -X DELETE $(API)/statements/$$n > /dev/null && echo "deleted $$n"; done

clean: undeploy ## Also remove the volume objects and build/ (the data stays)
	-$(K) delete -f k8s/data-volume.yaml --ignore-not-found
	rm -rf build
