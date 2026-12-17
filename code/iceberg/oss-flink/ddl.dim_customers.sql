CREATE TABLE IF NOT EXISTS dim_customers (
    customer_id BIGINT,
    name STRING,
    city STRING,
    signup_date DATE,
    segment STRING,
    PRIMARY KEY (customer_id) NOT ENFORCED
) WITH ('format-version' = '2', 'write.upsert.enabled' = 'true');
