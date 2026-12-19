CREATE TABLE employees (
    emp_id INT,
    name STRING,
    dept_id INT
) WITH (
    'connector' = 'filesystem',
    'path' = '/data/employees.csv',
    'format' = 'csv'
)
