-- Regular streaming join of the three sources (state kept until table.exec.state.ttl). The Iceberg dimensions are not used as the
-- join side: the Iceberg connector has no lookup join and its streaming read ignores the deletes an upsert table produces.
INSERT INTO dim_enriched_rides
SELECT r.ride_id, r.customer_id, c.name, c.city, c.segment,
       r.driver_id, d.name, d.city, d.vehicle_type,
       r.pickup_zone, r.dropoff_zone, r.distance_km, r.duration_min, r.fare, r.status, r.driver_rating,
       CAST(r.event_time AS TIMESTAMP(6))
FROM default_catalog.default_database.src_car_rides AS r
JOIN default_catalog.default_database.src_customers AS c ON r.customer_id = c.customer_id
JOIN default_catalog.default_database.src_drivers AS d ON r.driver_id = d.driver_id;
