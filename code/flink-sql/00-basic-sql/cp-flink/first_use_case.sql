-- Employees per department, run by the SQL runner inside a FlinkApplication.
-- Same logic as ../oss-flink/first_use_case.sql; the CSV files live on the volume mounted at /data.
SET 'execution.runtime-mode' = 'batch';

CREATE TABLE employees (
    emp_id INT,
    name STRING,
    dept_id INT
) WITH (
    'connector' = 'filesystem',
    'path' = '/data/employees.csv',
    'format' = 'csv'
);

CREATE TABLE department_counts (
    dept_id INT,
    emp_count BIGINT NOT NULL
) WITH (
    'connector' = 'filesystem',
    'path' = '/data/dept_count',
    'format' = 'csv'
);

-- OVERWRITE keeps the result idempotent: rerunning the application does not append duplicate rows.
INSERT OVERWRITE department_counts
WITH deduplicated_employees AS (
    SELECT * FROM (
        SELECT *,
            ROW_NUMBER() OVER (PARTITION BY emp_id ORDER BY emp_id DESC) AS row_num
        FROM employees
    ) WHERE row_num = 1
)
SELECT dept_id, COUNT(*) AS emp_count FROM deduplicated_employees GROUP BY dept_id;
