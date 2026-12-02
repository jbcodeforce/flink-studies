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
 */
public class MongoSinkTableJob {

    public static void main(String[] args) throws Exception {
        String mongoUri = System.getenv().getOrDefault("MONGO_URI", "mongodb://localhost:27017");
        String database = System.getenv().getOrDefault("MONGO_DATABASE", "shop");

        Configuration conf = new Configuration();
        conf.setString("execution.checkpointing.interval", "10 s");
        TableEnvironment tEnv =
                TableEnvironment.create(
                        EnvironmentSettings.newInstance().inStreamingMode().withConfiguration(conf).build());

        // Source: datagen, 5 orders/s over 10 customers. The sequence kind keeps the whole sequence in
        // checkpoint state, so keep it small (100000 values is about 5.5 hours of data at 5 rows/s).
        tEnv.createTemporaryTable(
                "orders",
                TableDescriptor.forConnector("datagen")
                        .schema(
                                Schema.newBuilder()
                                        .column("order_id", DataTypes.BIGINT())
                                        .column("customer_id", DataTypes.INT())
                                        .column("amount", DataTypes.DOUBLE())
                                        .columnByExpression("order_ts", "CAST(LOCALTIMESTAMP AS TIMESTAMP(3))")
                                        .build())
                        .option("rows-per-second", "5")
                        .option("fields.order_id.kind", "sequence")
                        .option("fields.order_id.start", "1")
                        .option("fields.order_id.end", "100000")
                        .option("fields.customer_id.min", "1")
                        .option("fields.customer_id.max", "10")
                        .option("fields.amount.min", "10")
                        .option("fields.amount.max", "500")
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
                        .option("sink.buffer-flush.max-rows", "100")
                        .option("sink.buffer-flush.interval", "2s")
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
                        .option("sink.buffer-flush.max-rows", "100")
                        .option("sink.buffer-flush.interval", "2s")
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
