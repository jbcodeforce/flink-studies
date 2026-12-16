# Reefer Anomaly Detection — Local Docker (OSS Flink)

## Goal

Run reefer-anomaly-detection locally with Kafka and Flink via Docker Compose.

## Status

WIP. Scaffold: compose brings up Kafka + Flink; customize SQL under `sql/` when added.

## Implementation approach

- **No Terraform.** [docker-compose.yml](docker-compose.yml) starts a single-node KRaft Kafka (`confluentinc/cp-kafka:8.2.0`), an init container that creates the topic `reefer-sensors` (4 partitions), and a Flink 2.3.0 JobManager and TaskManager (2 slots).
- **Application logic:** none yet in this folder. Add Flink SQL under `sql/` for the anomaly rules; the sensor producers are in [../python/producers/](../python/producers/). [scripts/run_demo.sh](scripts/run_demo.sh) starts the stack and waits for the Flink UI.

## Prerequisites

- Docker Compose v2

## How to run

```bash
docker compose up -d --build
./scripts/run_demo.sh
```

Kafka topic (auto-created): `reefer-sensors`

## How to validate

The stack is a scaffold, so validation covers the infrastructure only:

1. `docker compose ps`: `broker`, `jobmanager` and `taskmanager` are up, and `init-kafka` exited with code 0 (log line `Topic reefer-sensors ready.`).
2. `curl -s http://localhost:8081/overview` answers, with one TaskManager registered and 2 slots (Flink UI at `http://localhost:8081`).
3. `docker compose exec broker kafka-topics --bootstrap-server broker:29092 --list` includes `reefer-sensors`.

Once SQL is added, validate the anomaly output by consuming its sink topic.

## Troubleshooting

See [assistants/jump_start_demo/reference/local-docker.md](../../../assistants/jump_start_demo/reference/local-docker.md).
