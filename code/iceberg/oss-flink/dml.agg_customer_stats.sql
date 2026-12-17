-- Totals per customer joined with the most frequent pickup zone (ties: alphabetical). Both sides are updating streams.
INSERT INTO agg_customer_stats
SELECT t.customer_id, t.customer_name, t.rides, t.total_spent, t.avg_fare, z.pickup_zone
FROM (
    SELECT customer_id, MAX(customer_name) AS customer_name, COUNT(*) AS rides, SUM(fare) AS total_spent,
           CAST(SUM(fare) AS DECIMAL(38, 6)) / COUNT(*) AS avg_fare
    FROM dim_enriched_rides /*+ OPTIONS('streaming'='true', 'starting-strategy'='TABLE_SCAN_THEN_INCREMENTAL', 'monitor-interval'='5s') */
    GROUP BY customer_id
) AS t
JOIN (
    SELECT customer_id, pickup_zone FROM (
        SELECT customer_id, pickup_zone,
               ROW_NUMBER() OVER (PARTITION BY customer_id ORDER BY cnt DESC, pickup_zone ASC) AS rn
        FROM (
            SELECT customer_id, pickup_zone, COUNT(*) AS cnt
            FROM dim_enriched_rides /*+ OPTIONS('streaming'='true', 'starting-strategy'='TABLE_SCAN_THEN_INCREMENTAL', 'monitor-interval'='5s') */
            GROUP BY customer_id, pickup_zone
        )
    ) WHERE rn = 1
) AS z ON t.customer_id = z.customer_id;
