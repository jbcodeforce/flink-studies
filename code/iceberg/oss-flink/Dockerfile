# Flink with the Iceberg runtime, the AWS bundle (S3FileIO) and the Hadoop client classes the Iceberg Flink catalog loads.
FROM flink:2.3.1-java17
ARG ICEBERG_VERSION=1.12.0
ARG HADOOP_VERSION=3.4.1
ARG MVN=https://repo1.maven.org/maven2
RUN cd /opt/flink/lib \
 && curl -fLO ${MVN}/org/apache/iceberg/iceberg-flink-runtime-2.3/${ICEBERG_VERSION}/iceberg-flink-runtime-2.3-${ICEBERG_VERSION}.jar \
 && curl -fLO ${MVN}/org/apache/iceberg/iceberg-aws-bundle/${ICEBERG_VERSION}/iceberg-aws-bundle-${ICEBERG_VERSION}.jar \
 && curl -fLO ${MVN}/org/apache/hadoop/hadoop-client-api/${HADOOP_VERSION}/hadoop-client-api-${HADOOP_VERSION}.jar \
 && curl -fLO ${MVN}/org/apache/hadoop/hadoop-client-runtime/${HADOOP_VERSION}/hadoop-client-runtime-${HADOOP_VERSION}.jar
