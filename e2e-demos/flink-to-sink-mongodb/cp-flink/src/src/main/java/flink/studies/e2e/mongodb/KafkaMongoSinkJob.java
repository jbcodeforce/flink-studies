package flink.studies.e2e.mongodb;

import static org.apache.flink.table.api.Expressions.$;
import static org.apache.flink.table.api.Expressions.lit;
import static org.apache.flink.table.api.Expressions.toTimestampLtz;

import org.apache.flink.configuration.Configuration;
import org.apache.flink.table.api.DataTypes;
import org.apache.flink.table.api.EnvironmentSettings;
import org.apache.flink.table.api.Schema;
import org.apache.flink.table.api.StatementSet;
import org.apache.flink.table.api.Table;
import org.apache.flink.table.api.TableDescriptor;
import org.apache.flink.table.api.TableEnvironment;

/**
 * Table API job reading orders from a Kafka topic and writing them to MongoDB with the Flink MongoDB
 * connector. Same two sinks and same aggregate as {@code MongoSinkTableJob} of the oss-flink variant; only
 * the source differs (Kafka JSON instead of datagen).
 *
 * <ul>
 *   <li>{@code customer_totals}: sink WITH a primary key, so the connector upserts (key becomes _id).
 *   <li>{@code orders_raw}: sink WITHOUT a primary key, so the connector only inserts (append mode).
 * </ul>
 *
 * <p>Kafka messages are JSON: {@code {"order_id": 1, "customer_id": 3, "amount": 12.5, "order_ts":
 * 1796259654201}} where {@code order_ts} is epoch milliseconds (UTC), converted to TIMESTAMP(3) in UTC.
 *
 * <p>Settings are environment variables of the JobManager and TaskManager pods:
 *
 * <ul>
 *   <li>{@code KAFKA_BOOTSTRAP_SERVERS} (default {@code kafka.confluent.svc.cluster.local:9071}), {@code
 *       TOPIC} (default {@code orders}), {@code GROUP_ID} (default {@code flink-mongo-sink}), {@code
 *       START_MODE} (default {@code earliest-offset}, or {@code latest-offset}, {@code group-offsets}).
 *   <li>{@code MONGO_URI} (default: local, no auth), {@code MONGO_DATABASE} (default {@code shop}).
 *   <li>{@code PARALLELISM} (default 1): default parallelism of all operators. Above the number of topic
 *       partitions, the extra source subtasks stay idle.
 *   <li>{@code SINK_FLUSH_MAX_ROWS} (default 100) and {@code SINK_FLUSH_INTERVAL} (default 2s): MongoDB
 *       sink buffering, the main throughput versus latency trade-off.
 * </ul>
 */
public class KafkaMongoSinkJob {

    private static String env(String name, String defaultValue) {
        return System.getenv().getOrDefault(name, defaultValue);
    }

    public static void main(String[] args) throws Exception {
        String bootstrap = env("KAFKA_BOOTSTRAP_SERVERS", "kafka.confluent.svc.cluster.local:9071");
        String topic = env("TOPIC", "orders");
        String groupId = env("GROUP_ID", "flink-mongo-sink");
        String startMode = env("START_MODE", "earliest-offset");
        String mongoUri = env("MONGO_URI", "mongodb://localhost:27017");
        String database = env("MONGO_DATABASE", "shop");
        String flushMaxRows = env("SINK_FLUSH_MAX_ROWS", "100");
        String flushInterval = env("SINK_FLUSH_INTERVAL", "2s");

        Configuration conf = new Configuration();
        conf.setString("execution.checkpointing.interval", "10 s");
        conf.setString("table.exec.resource.default-parallelism", env("PARALLELISM", "1"));
        // The TIMESTAMP(3) written to MongoDB is the UTC wall clock of the epoch milliseconds
        conf.setString("table.local-time-zone", "UTC");
        TableEnvironment tEnv =
                TableEnvironment.create(
                        EnvironmentSettings.newInstance().inStreamingMode().withConfiguration(conf).build());

        // Source: Kafka topic, JSON values. order_ts arrives as epoch milliseconds (BIGINT).
        tEnv.createTemporaryTable(
                "orders_kafka",
                TableDescriptor.forConnector("kafka")
                        .schema(
                                Schema.newBuilder()
                                        .column("order_id", DataTypes.BIGINT())
                                        .column("customer_id", DataTypes.INT())
                                        .column("amount", DataTypes.DOUBLE())
                                        .column("order_ts", DataTypes.BIGINT())
                                        .build())
                        .option("topic", topic)
                        .option("properties.bootstrap.servers", bootstrap)
                        .option("properties.group.id", groupId)
                        .option("scan.startup.mode", startMode)
                        .format("json")
                        .build());

        // Sink 1: upsert mode because of the primary key
        tEnv.createTemporaryTable(
                "customer_totals",
                TableDescriptor.forConnector("mongodb")
                        .schema(
                                Schema.newBuilder()
                                        .column("customer_id", DataTypes.INT().notNull())
                                        .column("order_count", DataTypes.BIGINT())
                                        .column("total_amount", DataTypes.DOUBLE())
                                        .primaryKey("customer_id")
                                        .build())
                        .option("uri", mongoUri)
                        .option("database", database)
                        .option("collection", "customer_totals")
                        .option("sink.buffer-flush.max-rows", flushMaxRows)
                        .option("sink.buffer-flush.interval", flushInterval)
                        .build());

        // Sink 2: append mode (no primary key), MongoDB generates _id
        tEnv.createTemporaryTable(
                "orders_raw",
                TableDescriptor.forConnector("mongodb")
                        .schema(
                                Schema.newBuilder()
                                        .column("order_id", DataTypes.BIGINT())
                                        .column("customer_id", DataTypes.INT())
                                        .column("amount", DataTypes.DOUBLE())
                                        .column("order_ts", DataTypes.TIMESTAMP(3))
                                        .build())
                        .option("uri", mongoUri)
                        .option("database", database)
                        .option("collection", "orders_raw")
                        .option("sink.buffer-flush.max-rows", flushMaxRows)
                        .option("sink.buffer-flush.interval", flushInterval)
                        .build());

        // Epoch milliseconds -> TIMESTAMP_LTZ(3) -> TIMESTAMP(3) (UTC, see table.local-time-zone)
        Table orders =
                tEnv.from("orders_kafka")
                        .select(
                                $("order_id"),
                                $("customer_id"),
                                $("amount"),
                                toTimestampLtz($("order_ts"), lit(3))
                                        .cast(DataTypes.TIMESTAMP(3))
                                        .as("order_ts"));

        Table totals =
                orders.groupBy($("customer_id"))
                        .select(
                                $("customer_id"),
                                $("order_id").count().as("order_count"),
                                $("amount").sum().as("total_amount"));

        StatementSet set = tEnv.createStatementSet();
        set.add(totals.insertInto("customer_totals"));
        set.add(orders.insertInto("orders_raw"));
        set.execute();
    }
}
