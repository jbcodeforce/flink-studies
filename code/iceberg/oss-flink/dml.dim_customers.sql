INSERT INTO dim_customers
SELECT customer_id, name, city, signup_date, segment FROM default_catalog.default_database.src_customers;
