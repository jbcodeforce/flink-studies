# Employees Aggregation on Confluent Platform for Flink

## Goal

Count employees per department from the same CSV as the other Flavors, on Flink managed by Confluent Manager for Apache Flink (CMF) in a local Kubernetes cluster (Colima). The CSV is read and the result written through a volume mounted in the Flink pods.

## Status

WIP, not yet run end to end: written while the Colima cluster was unavailable. Requires a Kubernetes cluster with CMF. Open points to confirm on a live cluster: that filesystem tables created in the CMF Kafka catalog are usable by the next statement, that the Environment pod template mounts `/data` in the statement pods, and that `execution.runtime-mode: batch` is accepted as a statement `flinkConfiguration`.

## Implementation approach

Three CMF Statements, submitted in order and each waited to COMPLETED:

| Statement | SQL |
| --- | --- |
| `e000-ddl-employees` | [ddl.employees.sql](./ddl.employees.sql), the CSV source |
| `e000-ddl-department-counts` | [ddl.department_counts.sql](./ddl.department_counts.sql), the CSV sink |
| `e000-dml-department-counts` | [dml.department_counts.sql](./dml.department_counts.sql), deduplicate then count; `INSERT OVERWRITE` so a rerun does not duplicate rows |

- [k8s/statement.json](./k8s/statement.json) is the spec template (catalog, database, compute pool, batch mode). `make specs` fills it from each SQL file into `build/`.
- [k8s/data-volume.yaml](./k8s/data-volume.yaml): a hostPath volume on the Study's `data/` folder. Colima mounts that folder writable in the VM at the same path, so `/data` in the pods is the host's `../data`.
- [k8s/environment.json](./k8s/environment.json): the CMF Environment whose pod template mounts that volume at `/data`. The pods run as root because the host mount is owned by the host user.
- The paths are `/data/...`, otherwise the SQL matches [oss-flink](../oss-flink/first_use_case.sql). The Kafka variant of this Study is in [01-kafka-flink/cp-flink](../../01-kafka-flink/cp-flink/).

## How to run

Run the commands from the `00-basic-sql/cp-flink` folder.

1. Start Colima with the data folder mounted writable, then install cert-manager and CMF (the kubectl context is `colima-<profile>`):
   ```sh
   COLIMA_PROFILE=j9r VM_MOUNTS="$(cd .. && pwd)/data:w" ../../../../deployment/k8s/start_colima.sh start
   ```
   Then follow [deployment/k8s/cmf](../../../../deployment/k8s/cmf/README.md) and create the Kafka catalog and database (`make create_kafka_catalog create_database` there).
2. Port-forward CMF in another terminal:
   ```sh
   kubectl --context colima-j9r port-forward svc/cmf-service 8084:80 -n confluent
   ```
3. Create the volume, Environment and compute pool, then deploy the statements:
   ```sh
   make volume env pool deploy
   ```

Settings: `KCTX` (`colima-j9r`), `CMF_URL` (`http://localhost:8084`), `ENV_NAME` (`basic-sql-env`), `POOL` (`pool1`), `CATALOG` (`dev-catalog`), `DATABASE` (`kafka-db`). `make help` lists the targets and `make status` shows each statement phase.

Clean up with `make clean`: it deletes the statements and the volume objects and keeps the data. The tables stay in the catalog until dropped.

## How to validate

```sh
make validate
```

It reads `../data/dept_count/*` on the host and expects 101->5, 102->5, 103->4, 104->1. The result files are written by the Flink pods, so this proves the volume is shared both ways.
