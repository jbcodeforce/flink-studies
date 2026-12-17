INSERT INTO fact_rides
SELECT ride_id, customer_id, driver_id, pickup_zone, dropoff_zone, distance_km, duration_min, fare, status, driver_rating,
       CAST(event_time AS TIMESTAMP(6))
FROM default_catalog.default_database.src_car_rides;
