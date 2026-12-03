# cp-flink demo: Kafka -> Flink (Confluent Platform, CMF) -> MongoDB, all on Kubernetes.
# Targets are added sub-task by sub-task, see cp-flink-kafka-mongodb-plan.md.

KUBE_CONTEXT ?= colima-flink-mongo
NS           ?= confluent
PARTITIONS   ?= 4
TOPIC        ?= orders

KUBECTL := kubectl --context $(KUBE_CONTEXT)

.PHONY: help vm-up vm-status kafka-up kafka-status topic-create topic-describe topic-delete \
        mongo-secret mongo-up mongo-verify mongo-down \
        producer-build producer-run producer-logs producer-delete \
        build image deploy status undeploy flink-ui

help:
	@echo "make vm-up            - create/start the dedicated Colima VM (scripts/colima-vm.sh)"
	@echo "make vm-status        - VM, node and inotify limits"
	@echo "make kafka-up         - one KRaft controller + one Kafka broker (CFK) and the KafkaRestClass"
	@echo "make kafka-status     - Kafka pods and bootstrap address"
	@echo "make topic-create     - create the '$(TOPIC)' topic, PARTITIONS=$(PARTITIONS)"
	@echo "make topic-describe   - partitions, leaders and end offsets as seen by the broker"
	@echo "make topic-delete     - delete the topic (and its data)"
	@echo "make mongo-secret     - create Secret mongo-credentials from .env (copy .env.example first)"
	@echo "make mongo-up         - MongoDB StatefulSet (needs mongo-secret first)"
	@echo "make mongo-verify     - counts and sample documents of the shop database"
	@echo "make mongo-down       - delete MongoDB, its Secret and its data volume"
	@echo "make producer-build   - build the order generator image into the Colima Docker daemon"
	@echo "make producer-run     - run the generator Job, RATE=$(RATE) COUNT=$(COUNT) (DURATION_SECONDS, NUM_CUSTOMERS, ORDER_ID_START)"
	@echo "make producer-logs    - follow the generator Job logs"
	@echo "make producer-delete  - delete the generator Job"
	@echo "make build            - mvn package: the shaded job jar in src/target"
	@echo "make image            - build the Flink image ($(FLINK_IMAGE)) into the Colima Docker daemon"
	@echo "make deploy           - apply the FlinkApplication (PARALLELISM=$(PARALLELISM) TM_SLOTS=$(TM_SLOTS) START_MODE=$(START_MODE) ...)"
	@echo "make status           - FlinkApplication, CMF status and Flink pods"
	@echo "make undeploy         - delete the FlinkApplication"
	@echo "make flink-ui         - port-forward the Flink UI to http://localhost:8081"
	@echo ""
	@echo "Settings: KUBE_CONTEXT=$(KUBE_CONTEXT) NS=$(NS) PARTITIONS=$(PARTITIONS) TOPIC=$(TOPIC)"

vm-up:
	./scripts/colima-vm.sh start

vm-status:
	./scripts/colima-vm.sh status

kafka-up:
	$(KUBECTL) apply -f k8s/kafka.yaml
	$(KUBECTL) -n $(NS) wait --for=condition=Ready pod/kraftcontroller-0 --timeout=300s
	$(KUBECTL) -n $(NS) wait --for=condition=Ready pod/kafka-0 --timeout=300s

kafka-status:
	$(KUBECTL) -n $(NS) get pods -l 'app in (kafka,kraftcontroller)'
	@echo "Bootstrap inside the cluster: kafka.$(NS).svc.cluster.local:9071"

# Changing PARTITIONS on an existing topic only works upward (Kafka cannot reduce partitions): delete it first.
topic-create:
	PARTITIONS=$(PARTITIONS) envsubst < k8s/topic.yaml | $(KUBECTL) apply -f -
	$(KUBECTL) -n $(NS) wait --for=jsonpath='{.status.state}'=CREATED kafkatopic/$(TOPIC) --timeout=120s

topic-describe:
	$(KUBECTL) -n $(NS) exec kafka-0 -c kafka -- kafka-topics --bootstrap-server localhost:9092 --describe --topic $(TOPIC)
	$(KUBECTL) -n $(NS) exec kafka-0 -c kafka -- kafka-get-offsets --bootstrap-server localhost:9092 --topic $(TOPIC)

topic-delete:
	$(KUBECTL) -n $(NS) delete kafkatopic $(TOPIC) --ignore-not-found

# ---------------------- MongoDB ----------------------
MONGO_DB ?= shop

# The Secret is built from .env through a temporary env file (not through command line arguments, which
# would expose the password in the process list). MONGO_URI is the one the Flink job reads.
mongo-secret:
	@test -f .env || { echo "missing .env: copy .env.example to .env and set MONGO_PASSWORD" >&2; exit 1; }
	@set -a; . ./.env; set +a; \
	: "$${MONGO_USER:?set MONGO_USER in .env}" "$${MONGO_PASSWORD:?set MONGO_PASSWORD in .env}"; \
	tmp=$$(mktemp); trap 'rm -f "$$tmp"' EXIT; \
	printf 'MONGO_USER=%s\nMONGO_PASSWORD=%s\nMONGO_URI=mongodb://%s:%s@mongo.$(NS).svc.cluster.local:27017/?authSource=admin\n' \
	  "$$MONGO_USER" "$$MONGO_PASSWORD" "$$MONGO_USER" "$$MONGO_PASSWORD" > "$$tmp"; \
	$(KUBECTL) -n $(NS) create secret generic mongo-credentials --from-env-file="$$tmp" --dry-run=client -o yaml \
	  | $(KUBECTL) apply -f -

mongo-up:
	$(KUBECTL) apply -f k8s/mongodb.yaml
	$(KUBECTL) -n $(NS) rollout status statefulset/mongo --timeout=300s

mongo-verify:
	@set -a; . ./.env; set +a; \
	$(KUBECTL) -n $(NS) exec mongo-0 -- mongosh --quiet -u "$$MONGO_USER" -p "$$MONGO_PASSWORD" --authenticationDatabase admin $(MONGO_DB) --eval '\
	  print("orders_raw count: " + db.orders_raw.countDocuments()); \
	  print("customer_totals count: " + db.customer_totals.countDocuments()); \
	  printjson(db.customer_totals.find().sort({_id: 1}).limit(5).toArray());'

mongo-down:
	$(KUBECTL) delete -f k8s/mongodb.yaml --ignore-not-found
	$(KUBECTL) -n $(NS) delete pvc data-mongo-0 --ignore-not-found
	$(KUBECTL) -n $(NS) delete secret mongo-credentials --ignore-not-found

# ---------------------- Order generator ----------------------
PRODUCER_IMAGE   ?= order-producer:0.1.0
RATE             ?= 1000
COUNT            ?= 100000
DURATION_SECONDS ?= 0
NUM_CUSTOMERS    ?= 10
ORDER_ID_START   ?= 1

# The Colima VM uses the docker runtime, so an image built with the colima-flink-mongo docker context
# is visible to k3s (imagePullPolicy: Never in the Job).
producer-build:
	docker --context $(KUBE_CONTEXT) build -t $(PRODUCER_IMAGE) producer

# A Job spec is immutable: delete the previous run, then create the new one.
producer-run:
	$(KUBECTL) -n $(NS) delete job order-producer --ignore-not-found
	TOPIC=$(TOPIC) RATE=$(RATE) COUNT=$(COUNT) DURATION_SECONDS=$(DURATION_SECONDS) \
	NUM_CUSTOMERS=$(NUM_CUSTOMERS) ORDER_ID_START=$(ORDER_ID_START) \
	envsubst < k8s/producer-job.yaml | $(KUBECTL) apply -f -

producer-logs:
	$(KUBECTL) -n $(NS) logs -f job/order-producer

producer-delete:
	$(KUBECTL) -n $(NS) delete job order-producer --ignore-not-found

# ---------------------- Flink application (CMF) ----------------------
FLINK_APP           ?= kafka-to-mongo
FLINK_IMAGE         ?= kafka-mongo-sink:0.1.0
PARALLELISM         ?= 1
TM_SLOTS            ?= 2
GROUP_ID            ?= flink-mongo-sink
START_MODE          ?= earliest-offset
SINK_FLUSH_MAX_ROWS ?= 100
SINK_FLUSH_INTERVAL ?= 2s

build:
	cd src && mvn -q -B package

image: build
	docker --context $(KUBE_CONTEXT) build -t $(FLINK_IMAGE) src

# Changing a variable (PARALLELISM, START_MODE, ...) and running deploy again updates the application.
# The list after envsubst keeps any other $ in the manifest untouched.
deploy:
	FLINK_IMAGE=$(FLINK_IMAGE) PARALLELISM=$(PARALLELISM) TM_SLOTS=$(TM_SLOTS) TOPIC=$(TOPIC) GROUP_ID=$(GROUP_ID) \
	START_MODE=$(START_MODE) SINK_FLUSH_MAX_ROWS=$(SINK_FLUSH_MAX_ROWS) SINK_FLUSH_INTERVAL=$(SINK_FLUSH_INTERVAL) \
	envsubst '$$FLINK_IMAGE $$PARALLELISM $$TM_SLOTS $$TOPIC $$GROUP_ID $$START_MODE $$SINK_FLUSH_MAX_ROWS $$SINK_FLUSH_INTERVAL' \
	  < k8s/flink-application.yaml | $(KUBECTL) apply -f -

status:
	$(KUBECTL) -n $(NS) get flinkapplication $(FLINK_APP) -o jsonpath='{.status}{"\n"}'
	$(KUBECTL) -n $(NS) get flinkdeployment $(FLINK_APP) 2>&1 || true
	$(KUBECTL) -n $(NS) get pods -l app=$(FLINK_APP)

undeploy:
	$(KUBECTL) -n $(NS) delete flinkapplication $(FLINK_APP) --ignore-not-found

flink-ui:
	@echo "Flink UI: http://localhost:8081 (Ctrl-C to stop)"
	$(KUBECTL) -n $(NS) port-forward --address 127.0.0.1 svc/$(FLINK_APP)-rest 8081:8081
