# Employees Aggregation on Confluent Platform for Flink

## Goal

Count employees per department from the same CSV as the other Flavors, on Flink managed by Confluent Manager for Apache Flink (CMF) in a local Kubernetes cluster (Colima). The CSV is read and the result written through a volume mounted in the Flink pods.

## Status

WIP: not yet run end to end. Requires a Kubernetes cluster with CMF. Why not CMF Statements: tested on CMF 2.5, a Statement accepts one SQL statement only, and the Kafka catalog rejects any connector except `confluent`, so a Statement cannot read a CSV file. This Flavor runs the SQL as a script in a FlinkApplication instead. The Kafka variant on Statements is in [01-kafka-flink/cp-flink](../../01-kafka-flink/cp-flink/).

## Implementation approach

- [first_use_case.sql](./first_use_case.sql): the same statements as [oss-flink](../oss-flink/first_use_case.sql), with `/data` paths and `INSERT OVERWRITE`, so a rerun does not duplicate rows.
- The SQL runner ([code/flink-java/sql-runner](../../../flink-java/sql-runner/)) executes the script. It applies the `SET` statements before it creates the table environment, which batch mode needs.
- [Dockerfile](./Dockerfile): the Confluent `cp-flink` image (Flink 1.19) with the runner jar and the script, built in the Docker of the Colima profile so k3s uses it without a registry.
- [k8s/data-volume.yaml](./k8s/data-volume.yaml): a hostPath volume on the Study's `data/` folder. Colima mounts that folder writable in the VM at the same path, so `/data` in the pods is the host's `../data`.
- [k8s/flinkapplication.json](./k8s/flinkapplication.json): the FlinkApplication submitted to CMF; its pod template mounts the volume at `/data`. The pods run as root because the host mount is owned by the host user.
- [k8s/environment.json](./k8s/environment.json): the CMF Environment `basic-sql-env`.
- [Makefile](./Makefile): one target per step.

## How to run

Run the commands from the `00-basic-sql/cp-flink` folder.

1. Start Colima with the data folder mounted writable, then install cert-manager and CMF (the kubectl context is `colima-<profile>`):
   ```sh
   COLIMA_PROFILE=j9r VM_MOUNTS="$(cd .. && pwd)/data:w" ../../../../deployment/k8s/start_colima.sh start
   ```
   Then follow [deployment/k8s/cmf](../../../../deployment/k8s/cmf/README.md).
2. Port-forward CMF in another terminal:
   ```sh
   kubectl --context colima-j9r port-forward svc/cmf-service 8084:80 -n confluent
   ```
3. Build, deploy and wait:
   ```sh
   make volume image env deploy wait
   ```

Settings: `KCTX` (`colima-j9r`), `CMF_URL` (`http://localhost:8084`), `ENV_NAME` (`basic-sql-env`), `NS` (`confluent`), `IMAGE`. `make help` lists the targets, `make status` shows the application status and `make logs` the JobManager log.

Clean up with `make clean`: it deletes the application and the volume objects and keeps the data.

## How to validate

```sh
make validate
```

It reads `../data/dept_count/*` on the host and expects 101->5, 102->5, 103->4, 104->1. The result files are written by the Flink pods, so this proves the volume is shared both ways. Delete stale files in `../data/dept_count/` first if the oss Flavor ran before, as its `INSERT` appends.
