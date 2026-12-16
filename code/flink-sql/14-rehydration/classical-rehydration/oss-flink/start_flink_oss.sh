export OSS_PATH=$PWD/../../../../../deployment/product-tar 

export FLINK_HOME=$OSS_PATH/flink-2.3.0
# Start the cluster
$OSS_PATH/start_flink_oss.sh start


# Then sql client in interactive mode connected via the SQL gateway
$FLINK_HOME/bin/sql-client.sh gateway --endpoint http://localhost:8084 -i init_session.sql
#$FLINK_HOME/bin/sql-client.sh embedded -i ./oss-flink/init_session.sql