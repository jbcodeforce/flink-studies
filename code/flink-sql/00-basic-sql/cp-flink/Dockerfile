# Confluent Platform Flink image with the SQL runner and the Study's SQL script.
# Build with `make image` (the jar is built from code/flink-java/sql-runner).
ARG FLINK_IMAGE=confluentinc/cp-flink:1.19.3-cp9-java17
FROM ${FLINK_IMAGE}

RUN mkdir -p /opt/flink/usrlib/sql-scripts
COPY build/sql-runner.jar /opt/flink/usrlib/sql-runner.jar
COPY first_use_case.sql /opt/flink/usrlib/sql-scripts/first_use_case.sql
