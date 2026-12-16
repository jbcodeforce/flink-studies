-- Live usage events from the local Kafka topic, JSON values, no Schema Registry.
-- Lives in the in-memory default_catalog (session only), fully qualified because
-- init_session.sql made local_iceberg the current catalog.
-- ${KAFKA_STARTUP} is earliest-offset for the first job and specific-offsets for the resumed job.
CREATE TABLE IF NOT EXISTS default_catalog.default_database.usage_events (
    key STRING,
    product_id STRING,
    feature_id STRING,
    event_id STRING,
    usage_count BIGINT,
    event_time STRING,
    event_ts AS CAST(event_time AS TIMESTAMP_LTZ(3)),
    kafka_partition INT METADATA FROM 'partition' VIRTUAL,
    kafka_offset BIGINT METADATA FROM 'offset' VIRTUAL
) WITH (
    'connector' = 'kafka',
    'topic' = '${TOPIC}',
    'properties.bootstrap.servers' = '${BOOTSTRAP}',
    'properties.group.id' = 'historical-fresh-mix-oss',
    ${KAFKA_STARTUP},
    'format' = 'json'
);
