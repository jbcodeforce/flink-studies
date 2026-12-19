---
title: "PyFlink"
source: flink-studies/docs/coding/pyflink.md
ingested:
tags: [flink, coding, python]
type: article
compiled: false
---
# PyFlink

[PyFlink](https://nightlies.apache.org/flink/flink-docs-stable/api/python/index.html) supports Table API  and DataStream API. See the [corresponding FLIP 541](https://cwiki.apache.org/confluence/pages/viewpage.action?pageId=378473217).

* Confluent Cloud supports [Python Table API](https://docs.confluent.io/cloud/current/flink/get-started/quick-start-python-table-api.html)

## Installation

* Python 3.11
* The Flink Python API communicates with a Java process. Need Java 17 installed.
* Using uv: `uv add apache-flink` and for confluent cloud deployment: `uv add confluent-pyflink>=2.3.3`

=== "Confluent Cloud"
    Be sure to set environment variables.
    ```python
    from confluent_pyflink.table.utils import ConfluentSettings, ConfluentTools
    from confluent_pyflink.table import TableEnvironment, Row
    settings = ConfluentSettings.from_global_variables()
    env = TableEnvironment.create(settings)
    ```

=== "Apache Flink"

    ```python
    from pyflink.table import StreamTableEnvironment, EnvironmentSettings
     # Create a table environment
    settings = EnvironmentSettings.new_instance().in_streaming_mode().build()
    table_env = StreamTableEnvironment.create(env, settings)
    ```

## Current Studies

* Create tables and execute queries using SQL in String:
    ```python
        # Execute DDL statements
    table_env.execute_sql(source_ddl)
    table_env.execute_sql(sink_ddl)
    # Create a query
    table_env.sql_query("""
        SELECT word, COUNT(*) as count
        FROM source-table
        GROUP BY word
    """).execute_insert('sink-table')
    ```

* Using Table API
    ```python
    ```

* **Execute the code with uv**
    ```sh
    uv run flink_app_1.py
    ```


