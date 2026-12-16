# Flink and Apache binary

## Apache Flink OSS Update

**Updated 12/2025**

1. See in the release page -> [downloads](https://flink.apache.org/downloads/) the last version.
1. Verify java
    ```sh
    java --version
    ```
    Tested with Java 22.0.2

1. Update the VERSION variable inside the `install-flink-local.sh`
1. Run the install script. It should create a new folder with the new version. Remove old, not needed, version.
1. Start a JobManager, one TaskManager and the SQL Gateway with [start_flink_oss.sh](./start_flink_oss.sh). It works from any directory, so demos and studies can call it:
    ```sh
    # <version> is optional: defaults to $FLINK_VERSION, then to the latest flink-* folder here
    deployment/product-tar/start_flink_oss.sh start 2.3.0
    deployment/product-tar/start_flink_oss.sh status
    deployment/product-tar/start_flink_oss.sh stop 2.3.0
    ```
    * Flink UI / REST: `http://localhost:8081` (`JM_REST_PORT`)
    * SQL Gateway REST: `http://localhost:8084` (`SQL_GATEWAY_PORT`)
    * SQL client against the gateway: `flink-2.3.0/bin/sql-client.sh gateway --endpoint http://localhost:8084`
1. Verify the processes:
    ```sh
    ps aux | grep flink
    ```
    
1. Update dependants libraries
1. Validate SQL Client
    ```sh
    $FLINK_HOME/bin/sql-client.sh --library $FLINK_HOME/sql-lib
    ```

## Hadoop

Hadoop may be used as Iceberg catalog when using Flink connector, but it is also used for storage / filesystem layer. Stores catalog metadata directly on a Hadoop-compatible filesystem (such as HDFS or object storage) rather than a Hive Metastore. Note: Iceberg's documentation warns against using the HadoopCatalog on S3 because S3 lacks atomic rename guarantees for concurrent commits; it is mainly suited to HDFS or local/test setups where multiple engines aren't contending on object storage.

Other catalog can be Hive and REST.

Apache Polaris is an implementation of the Apache Iceberg REST Catalog specification. Flink connects to Polaris using Iceberg's REST catalog protocol over HTTP. Any engine that speaks the Iceberg REST catalog protocol (such as Spark, Trino, Dremio, Snowflake, or PyIceberg) can share the same tables and permissions.

## Kafka binary

1. See [download page](https://kafka.apache.org/downloads)
1. Update the VERSION variable inside the `install-kafka-local.sh`
1. Set cluster id
    ```sh
    KAFKA_CLUSTER_ID="$(bin/kafka-storage.sh random-uuid)"
    ```
1. Format logs directory
    ```sh
    bin/kafka-storage.sh format --standalone -t $KAFKA_CLUSTER_ID -c config/server.properties
    ```
1. Start the Kafka server:
    ```sh
    bin/kafka-server-start.sh config/server.properties
    ```