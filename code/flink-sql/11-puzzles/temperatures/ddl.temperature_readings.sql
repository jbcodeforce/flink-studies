
CREATE TABLE temperature_readings (
    temperature_id BIGINT,
  temperature_value BIGINT
)
 WITH ('changelog.mode' = 'append')