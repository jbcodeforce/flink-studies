INSERT INTO sensor_rules (tenant_id, parameter_id, rule_id, low_threshold, high_threshold, creation_date)
VALUES ('tenant_a', 1, 1, 500, 3000, TIMESTAMP '2024-01-01 00:00:00.000'),
       ('tenant_a', 2, 2, 600, 3200, TIMESTAMP '2024-01-01 00:00:00.000'),
       ('tenant_b', 1, 3, 400, 2500, TIMESTAMP '2024-01-01 00:00:00.000'),
       ('tenant_b', 2, 4, 450, 2800, TIMESTAMP '2024-01-01 00:00:00.000'),
       ('tenant_b', 2, 5, 700, 3500, TIMESTAMP '2024-01-01 12:00:00.000');
