INSERT OVERWRITE department_counts
WITH deduplicated_employees AS (
    SELECT * FROM (
        SELECT *,
            ROW_NUMBER() OVER (PARTITION BY emp_id ORDER BY emp_id DESC) AS row_num
        FROM employees
    ) WHERE row_num = 1
)
SELECT dept_id, COUNT(*) AS emp_count FROM deduplicated_employees GROUP BY dept_id
