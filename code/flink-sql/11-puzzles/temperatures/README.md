## Subject
Given a table of temperature readings, but some readings are missing. Please fill in the missing values with the larger of either the known previous value or the known following value. [See in DB](https://github.com/smpetersgithub/AdvancedSQLPuzzles/blob/main/Advanced%20SQL%20Puzzles/Advanced%20SQL%20Puzzles%20Markdown.md#puzzle-77---temperature-readings)

## The approach

Using window functions by creating "islands" (groups) of consecutive rows to carry the previous known value forward and the next known value backward, then taking the GREATEST (or CASE max) of the two.

## Solution in Ansi SQL

```sql
WITH grouped AS (
    SELECT 
        temperature_id,
        temperature_value,
        -- Increments every time a non-null value is encountered (carries previous value forward)
        COUNT(temperature_value) OVER (ORDER BY temperature_id) AS prev_grp,
        -- Increments in reverse order (carries following value backward)
        COUNT(temperature_value) OVER (ORDER BY temperature_id DESC) AS next_grp
    FROM temperature_readings
),
imputed AS (
    SELECT 
        temperature_id,
        temperature_value,
        MAX(temperature_value) OVER (PARTITION BY prev_grp) AS prev_val,
        MAX(temperature_value) OVER (PARTITION BY next_grp) AS next_val
    FROM grouped
)
SELECT 
    temperature_id,
    COALESCE(
        temperature_value,
        CASE 
            WHEN prev_val IS NULL THEN next_val
            WHEN next_val IS NULL THEN prev_val
            WHEN prev_val >= next_val THEN prev_val 
            ELSE next_val 
        END
    ) AS temperature_value
FROM imputed
ORDER BY temperature_id;
```

## Solution with Flink

* ROWS BETWEEN CURRENT ROW AND UNBOUNDED FOLLOWING are not supported in Flink

```sql
WITH backward_filled AS (
    SELECT 
        temperature_id,
        `$rowtime` AS ts,
        temperature_value,
        LAST_VALUE(temperature_value) OVER (
            PARTITION BY 1
            ORDER BY `$rowtime`
            RANGE BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW
        ) AS prev_val
    FROM temperature_readings
),
  forward_matched AS (
    SELECT 
        b.temperature_id,
        b.ts,
        b.temperature_value,
        b.prev_val,
        f.temperature_value AS next_val,
        ROW_NUMBER() OVER (
            PARTITION BY b.temperature_id 
            ORDER BY f.`$rowtime` ASC
        ) AS rn
    FROM backward_filled b
    LEFT JOIN temperature_readings f
        ON f.temperature_value IS NOT NULL
        AND f.`$rowtime` > b.ts
        AND f.`$rowtime` <= b.ts + INTERVAL '1' MILLISECOND
)
SELECT 
    temperature_id,
    COALESCE(
        temperature_value,
        GREATEST(prev_val, next_val)
    ) AS temperature_value
FROM forward_matched
WHERE rn = 1;
```

### Using CEP

```sql
SELECT 
    temperature_id,
    CASE 
        WHEN match_role = 'B' THEN GREATEST(prev_val, next_val)
        ELSE orig_val
    END AS temperature_value
FROM (
    SELECT *
    FROM temperature_readings
    MATCH_RECOGNIZE (
        ORDER BY event_time
        MEASURES
            CLASSIFIER() AS match_role,
            temperature_id AS temperature_id,
            temperature_value AS orig_val,
            A.temperature_value AS prev_val,
            C.temperature_value AS next_val
        ALL ROWS PER MATCH
        AFTER MATCH SKIP TO LAST C
        PATTERN (A B* C)
        DEFINE
            A AS A.temperature_value IS NOT NULL,
            B AS B.temperature_value IS NULL,
            C AS C.temperature_value IS NOT NULL
    )
);
```