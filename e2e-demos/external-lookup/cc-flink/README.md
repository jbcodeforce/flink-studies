# External lookup – Confluent Cloud Flink

## Goal

Run the source side of the external lookup demo on Confluent Cloud: declare the `payment_events` Flink table on the Kafka topic `payment-events`, which carries payment events with a `claim_id` to enrich. The target of the demo is an enrichment with claim metadata (`claim_amount`, `member_id`), described in [../README.md](../README.md); only the source table is implemented in this Flavor.

## Status

WIP, requires a Confluent Cloud environment. The folder holds one DDL: there is no `dml.*` statement, no `deploy_manifest.json` and no `Makefile`, so nothing is deployed by tooling yet. The lookup of claims and the failure routing (`CLAIM_NOT_FOUND`, `DB_ERROR`) run only in [../cp-flink/](../cp-flink/). A pure Flink SQL variant needs a claims table (for example a Kafka topic fed by CDC, or a lookup join through an external connector) that this folder does not provide.

## Implementation approach

- **No IaC in this folder.** Create the Kafka cluster, Schema Registry and Flink compute pool with [deployment/cc-terraform](../../../deployment/cc-terraform/).
- **Application logic:** [ddl.payment_events.sql](ddl.payment_events.sql) creates `payment_events` with the payment fields, an `event_time` column derived from `payment_date`, a 2 minute watermark, `json-registry` value format and startup from `earliest-offset`.
- **Shared assets at demo root:** the producer [../event-generator/](../event-generator/) writes the events (topic `payment-events`, set with `PAYMENT_GEN_KAFKA_TOPIC`), and the claims database is in [../database/](../database/).

## How to run

Prerequisites: a Confluent Cloud environment with a Flink compute pool, and credentials in `~/.confluent/.env` (never copy them into the repository).

1. Point the event generator at the Confluent Cloud cluster (see [../event-generator/README.md](../event-generator/README.md)) and send events to `payment-events`, so the topic and its schema exist.
2. Run [ddl.payment_events.sql](ddl.payment_events.sql) in the Flink SQL workspace or with the Confluent CLI (`confluent flink statement create`) in the compute pool.
3. Query the table to confirm the data flows.

## How to validate

In the Flink SQL workspace, after the generator has sent events:

```sql
SELECT payment_id, claim_id, payment_amount, event_time FROM payment_events LIMIT 10;
```

Expected: rows appear with a non-null `claim_id` and an `event_time` equal to `payment_date`. An empty result means the topic or its registered schema does not exist yet, or the generator is not running. Enrichment results (`enriched-payments`, `failed-payments`) can be validated only on the [cp-flink](../cp-flink/README.md#how-to-validate) Flavor for now.
