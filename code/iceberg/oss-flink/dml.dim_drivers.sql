INSERT INTO dim_drivers
SELECT driver_id, name, city, vehicle_type, joined_date FROM default_catalog.default_database.src_drivers;
