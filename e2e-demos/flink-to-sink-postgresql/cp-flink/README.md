# Flink to PostgreSQL sink – Confluent Platform / K8s

## Goal

Same pipeline (join topics → output topic → JDBC sink → PostgreSQL) deployed on Kubernetes with OSS Flink or Confluent Platform.

## Status

Ready. K8s manifests at [../k8s/](../k8s/) (topics, PostgreSQL, pgadmin).

## Implementation approach

- **No Terraform.** Use [../k8s/](../k8s/) and root [../start_colima.sh](../start_colima.sh) if needed.
- **Application logic:** Same as [../README.md](../README.md); deploy Flink and connector on K8s.

## How to run

From **demo root**: start Colima/K8s, apply k8s manifests, deploy Flink job and Kafka Connect JDBC sink. See [../README.md](../README.md).

## How to validate

1. Send records on the two input topics (orders and shipments) and run the Flink join statement.
2. Check the enriched orders in the output topic with a Kafka consumer.
3. Check the connector: `curl http://localhost:8083/connectors/<name>/status` reports `RUNNING`.
4. Query PostgreSQL (for example with pgadmin from [../k8s/](../k8s/)): the sink table holds one row per joined order. See [../README.md](../README.md).
