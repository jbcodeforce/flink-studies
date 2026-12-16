# Perf testing — Confluent Platform / CMF (Kubernetes)

## Goal

Run the perf passthrough job (`perf-input` to `perf-output`) on **Confluent Manager for Flink** using `confluentinc/cp-flink:2.2.0-cp2-java21`, aligned with [deployment/k8s/cmf](https://github.com/jbcodeforce/flink-studies/tree/master/deployment/k8s/cmf), to measure throughput and latency.

## Status

WIP. Scripts and manifests are in place; the Flink 2.2.0 image was not re-run end to end after the last layout changes. Requires a Kubernetes cluster with CMF and CFK.

## Implementation approach

- **No Terraform.** [k8s/flink-application.yaml](k8s/flink-application.yaml) is the CMF `FlinkApplication`; [`../k8s/`](../k8s/) holds the `KafkaTopic` CRs for `perf-input` and `perf-output`; [`../producer/k8s/`](../producer/k8s/) holds the load generator Job.
- **Application logic:** the Java job `sql-executor` (Table API plus SQL) from [`../flink-jobs/`](../flink-jobs/), packaged into the image by [build.sh](build.sh) and [Dockerfile](Dockerfile).
- **Automation:** shell scripts in [`../scripts/`](../scripts/) (`build-all.sh`, `deploy-k8s-cp.sh`, `create-topics.sh`, `run-benchmark-k8s.sh`).

## How to run

### Prerequisites

- CMF deployed (`make deploy` in `deployment/k8s/cmf`)
- Confluent Kafka (CFK) in cluster
- Docker, Maven, `kubectl`

### Build and deploy

```bash
cd e2e-demos/perf-testing
./scripts/build-all.sh
./cp-flink/build.sh
./scripts/deploy-k8s-cp.sh
```

Update Kafka bootstrap in [k8s/flink-application.yaml](k8s/flink-application.yaml) to match your namespace (default `kafka.confluent.svc.cluster.local:9092`).

### Topics and load

```bash
./scripts/create-topics.sh          # CP KafkaTopic CRs in namespace kafka
kubectl apply -f producer/k8s/      # producer Job
```

Or use [run-benchmark-k8s.sh](../scripts/run-benchmark-k8s.sh).

## How to validate

1. The FlinkApplication is running in CMF (CMF UI or `kubectl get flinkapplication`), with no restart loop in the JobManager logs.
2. With the producer Job running, set `BOOTSTRAP_SERVERS` (port-forward Kafka if needed) and run [`../scripts/validate-run.sh`](../scripts/validate-run.sh): it consumes `perf-output` and exits 0 when at least `MIN_MESSAGES` records arrive.
3. For throughput and latency, read records in and out and backpressure in the Flink web UI, and compare the payload `event_time` with the consume time. Metric guidance is in [../README.md](../README.md).

## Tuning lab

For TM memory / checkpoint exercises, you can still use [dedup-demo FlinkApplication](https://github.com/jbcodeforce/flink-studies/tree/master/e2e-demos/dedup-demo/cp-flink/flink-table-api/k8s/flink-application.yaml) as the stateful baseline and this demo only for load ([k8s tuning §10](https://jbcodeforce.github.io/flink-studies/cookbook/k8s_tuning/#10--lab-overview--tune-and-observe-a-flinkapplication)).
