-- Bounded: customer_id 1..N_CUSTOMERS. Attributes derive from the key, so the dimension and the enriched jobs agree.
CREATE TABLE IF NOT EXISTS default_catalog.default_database.src_customers (
    customer_id BIGINT,
    name AS CONCAT('customer-', CAST(customer_id AS STRING)),
    city AS ARRAY['Paris', 'Lyon', 'Nice', 'Lille', 'Nantes'][CAST(MOD(customer_id, 5) AS INT) + 1],
    signup_date AS CAST(TIMESTAMPADD(DAY, CAST(MOD(customer_id * 37, 700) AS INT), TIMESTAMP '2024-01-01 00:00:00') AS DATE),
    segment AS ARRAY['standard', 'premium', 'business'][CAST(MOD(customer_id, 3) AS INT) + 1]
) WITH (
    'connector' = 'datagen',
    'number-of-rows' = '${N_CUSTOMERS}',
    'fields.customer_id.kind' = 'sequence',
    'fields.customer_id.start' = '1',
    'fields.customer_id.end' = '${N_CUSTOMERS}'
);
