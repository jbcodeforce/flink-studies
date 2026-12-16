INSERT INTO sensors (tenant_id, sensor_id, parameter_id, measured_value, created_at)
VALUES ('tenant_a', 10, 1, 450,  TIMESTAMP '2024-01-01 01:00:00.000'),
       ('tenant_a', 11, 2, 1500, TIMESTAMP '2024-01-01 01:00:05.000'),
       ('tenant_b', 20, 1, 2600, TIMESTAMP '2024-01-01 02:00:00.000'),
       ('tenant_b', 21, 2, 650,  TIMESTAMP '2024-01-01 11:00:00.000'),
       ('tenant_b', 21, 2, 650,  TIMESTAMP '2024-01-01 13:00:00.000');
