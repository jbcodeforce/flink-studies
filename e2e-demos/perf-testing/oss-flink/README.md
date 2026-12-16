# Perf testing — OSS Flink (Kubernetes)

## Goal

Run the perf passthrough job (`perf-input` to `perf-output`) on Apache Flink **2.2.0** via the Flink Kubernetes Operator (FKO), to measure throughput and latency.

## Status

WIP. Manifests and scripts are in place; the Flink 2.2.0 image was not re-run end to end after the last layout changes. Requires a Kubernetes cluster with FKO and a reachable Kafka.

## Implementation approach

- **No Terraform.** [k8s/flink-deployment.yaml](k8s/flink-deployment.yaml) is the `FlinkDeployment`; the producer Job is in [`../producer/k8s/`](../producer/k8s/).
- **Application logic:** the Java job `sql-executor` (Table API plus SQL) from [`../flink-jobs/`](../flink-jobs/), packaged by [flink-sql-executor/build.sh](flink-sql-executor/build.sh) and its Dockerfile. A DataStream variant is described at the end.
- **Automation:** shell scripts in [`../scripts/`](../scripts/) (`build-all.sh`, `deploy-k8s-oss.sh`, `run-benchmark-k8s.sh oss`).

## How to run

### Prerequisites

- FKO installed; namespace `flink` and `ServiceAccount` `flink` (see [deployment/k8s/flink-oss](https://github.com/jbcodeforce/flink-studies/tree/master/deployment/k8s/flink-oss))
- Kafka reachable from the cluster (e.g. [deployment/k8s/cfk](https://github.com/jbcodeforce/flink-studies/tree/master/deployment/k8s/cfk))
- Docker, Maven, `kubectl`

### Build and deploy

```bash
cd e2e-demos/perf-testing
./scripts/build-all.sh
./oss-flink/flink-sql-executor/build.sh
# load image into kind/minikube if needed
./scripts/deploy-k8s-oss.sh
```

Adjust `BOOTSTRAP_SERVERS` in [k8s/flink-deployment.yaml](k8s/flink-deployment.yaml) if your Kafka service DNS differs.

### Observe and generate load

```bash
kubectl get flinkdeployment -n flink
kubectl port-forward svc/perf-sql-executor-rest 8081:8081 -n flink
```

Then run the shared producer (`kubectl apply -f ../producer/k8s/` or `../scripts/run-producer.sh`) from the demo root ([../README.md](../README.md) Phase 2).

## How to validate

1. `kubectl get flinkdeployment -n flink` shows the job `RUNNING` and `STABLE`; the Flink UI on `localhost:8081` shows records flowing through source and sink.
2. Set `BOOTSTRAP_SERVERS` and run [`../scripts/validate-run.sh`](../scripts/validate-run.sh): it consumes `perf-output` and exits 0 when at least `MIN_MESSAGES` records arrive.
3. For throughput and latency, use the Flink UI (records in and out, backpressure, checkpoints) and compare the payload `event_time` with the consume time.

## Datastream variant

Build a second image with `perf-datastream-job-0.1.0.jar` and set `entryClass` to `io.github.flinkstudies.perf.datastream.PerfDataStreamJob` (same env vars).
