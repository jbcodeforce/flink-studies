CREATE TABLE department_counts (
    dept_id INT,
    emp_count BIGINT NOT NULL
) WITH (
    'connector' = 'filesystem',
    'path' = '/data/dept_count',
    'format' = 'csv'
)
