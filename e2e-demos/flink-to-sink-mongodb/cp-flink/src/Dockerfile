# Flink job image: Confluent Platform Flink 1.18 plus the shaded job jar (Kafka and MongoDB connectors inside).
# Build the jar first: `make build` (mvn package), then `make image`.
FROM confluentinc/cp-flink:1.18.1-cp10-java17

# The base image runs as user flink (uid 9999) and has no /opt/flink/usrlib.
COPY --chown=flink:flink target/kafka-mongo-sink-job.jar /opt/flink/usrlib/kafka-mongo-sink-job.jar
