# Flink to MongoDB sink (cp-flink)

Planned, not implemented yet.

Intended approach: the same Table API job as [`../oss-flink/`](../oss-flink/), deployed on Kubernetes with the Flink Kubernetes Operator (`FlinkDeployment`). The MongoDB SQL connector jar is already shaded into the job jar, and MongoDB would run on the cluster or be provided externally, with the connection string stored in a Kubernetes Secret and exposed as `MONGO_URI`.
