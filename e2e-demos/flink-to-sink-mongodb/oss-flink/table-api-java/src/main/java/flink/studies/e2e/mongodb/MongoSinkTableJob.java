package flink.studies.e2e.mongodb;

import static org.apache.flink.table.api.Expressions.$;

import org.apache.flink.configuration.Configuration;
import org.apache.flink.table.api.DataTypes;
import org.apache.flink.table.api.EnvironmentSettings;
import org.apache.flink.table.api.Schema;
import org.apache.flink.table.api.StatementSet;
import org.apache.flink.table.api.Table;
import org.apache.flink.table.api.TableDescriptor;
import org.apache.flink.table.api.TableEnvironment;

/**
 * Table API job writing generated orders to MongoDB with the Flink MongoDB connector.
 *
 * <ul>
 *   <li>{@code customer_totals}: sink WITH a primary key, so the connector upserts (key becomes _id).
 *   <li>{@code orders_raw}: sink WITHOUT a primary key, so the connector only inserts (append mode).
 * </ul>
 *
 * The MongoDB uri is read from the MONGO_URI environment variable (default: local, no auth).
 *
 * <p>Load knobs for performance tests (environment variables of the {@code flink run} process):
 *
 * <ul>
 *   <li>{@code ROWS_PER_SECOND} (default 5): total generated orders per second, across all subtasks.
 *   <li>{@code ORDER_ID_KIND} (default {@code sequence}): {@code random} removes the 100000 rows
 *       limit of the sequence, so the job can run for as long as needed at high rates.
 *   <li>{@code PARALLELISM} (default 1): default parallelism of all operators.
 *   <li>{@code SINK_FLUSH_MAX_ROWS} (default 100) and {@code SINK_FLUSH_INTERVAL} (default 2s): MongoDB
 *       sink buffering, the main throughput versus latency trade-off.
 * </ul>
 */
public class MongoSinkTableJob {

    private static String env(String name, String defaultValue) {
        return System.getenv().getOrDefault(name, defaultValue);
    }

    public static void main(String[] args) throws Exception {
        String mongoUri = env("MONGO_URI", "mongodb://localhost:27017");
        String database = env("MONGO_DATABASE", "shop");
        String rowsPerSecond = env("ROWS_PER_SECOND", "5");
        boolean randomOrderId = "random".equalsIgnoreCase(env("ORDER_ID_KIND", "sequence"));
        String flushMaxRows = env("SINK_FLUSH_MAX_ROWS", "100");
        String flushInterval = env("SINK_FLUSH_INTERVAL", "2s");

        Configuration conf = new Configuration();
        conf.setString("execution.checkpointing.interval", "10 s");
        conf.setString("table.exec.resource.default-parallelism", env("PARALLELISM", "1"));
        TableEnvironment tEnv =
                TableEnvironment.create(
                        EnvironmentSettings.newInstance().inStreamingMode().withConfiguration(conf).build());

        // Source: datagen over 10 customers, 5 orders/s by default. The sequence kind keeps the whole
        // sequence in checkpoint state, so keep it small (100000 values is about 5.5 hours of data at 5
        // rows/s). Use ORDER_ID_KIND=random for long or high-rate runs.
        TableDescriptor.Builder ordersSource =
                TableDescriptor.forConnector("datagen")
                        .schema(
                                Schema.newBuilder()
                                        .column("order_id", DataTypes.BIGINT())
                                        .column("customer_id", DataTypes.INT())
                                        .column("amount", DataTypes.DOUBLE())
                                        .columnByExpression("order_ts", "CAST(LOCALTIMESTAMP AS TIMESTAMP(3))")
                                        .build())
                        .option("rows-per-second", rowsPerSecond)
                        .option("fields.customer_id.min", "1")
                        .option("fields.customer_id.max", "10")
                        .option("fields.amount.min", "10")
                        .option("fields.amount.max", "500");
        if (randomOrderId) {
            ordersSource
                    .option("fields.order_id.kind", "random")
                    .option("fields.order_id.min", "1")
                    .option("fields.order_id.max", String.valueOf(Long.MAX_VALUE));
        } else {
            ordersSource
                    .option("fields.order_id.kind", "sequence")
                    .option("fields.order_id.start", "1")
                    .option("fields.order_id.end", "100000");
        }
        tEnv.createTemporaryTable("orders", ordersSource.build());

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

        Table orders = tEnv.from("orders");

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
