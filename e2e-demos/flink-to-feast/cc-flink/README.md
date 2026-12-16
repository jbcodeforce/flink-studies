# Flink to Feast – Confluent Cloud

## Goal

Push real-time windowed aggregation features to Feast online store; use Confluent Cloud Flink and ML_PREDICT for model inference. See root [../README.md](../README.md) and [../feature_repo/](../feature_repo/).

## Status

WIP, not run end to end in this layout. Confluent Cloud Flink, ML_PREDICT, connections, models. Shared: feature_repo, kafka_consumer, model_serving at root.

## Implementation approach

- **No IaC in this folder.** K8s and Docker at root for consumers and model serving.
- **Application logic:** Feature definitions in [../feature_repo/](../feature_repo/); Kafka consumer and model serving at root.

## How to run

From **demo root**: configure feature store, run Kafka consumer to push to online store, deploy model serving. Use CC Flink with ML_PREDICT for inference. See root [README.md](../README.md).

## How to validate

Check that the feature views in the Feast online store return the windowed aggregates (see [../feature_repo/test_workflow.py](../feature_repo/test_workflow.py)) and that `model_serving` answers a prediction request. Not yet run end to end.

`deploy_manifest.json` (prefix `ff-`) has no statements: this demo ships no Flink SQL files, so `make deploy` is a no-op until DDL/DML are added.
