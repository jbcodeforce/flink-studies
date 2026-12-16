#!/bin/bash

if [ -z "$1" ]; then
    echo "Usage: $0 <hadoop-version>"
    echo "Example: $0 2.8.5"
    exit 1
fi

HADOOP_VERSION=$1
APACHE_HADOOP_URL=https://archive.apache.org/dist/hadoop/

curl ${APACHE_HADOOP_URL}/common/hadoop-${HADOOP_VERSION}/hadoop-${HADOOP_VERSION}.tar.gz --output hadoop-${HADOOP_VERSION}.tar.gz
tar xzvf hadoop-${HADOOP_VERSION}.tar.gz
HADOOP_HOME=`pwd`/hadoop-${HADOOP_VERSION}

export HADOOP_CLASSPATH=`$HADOOP_HOME/bin/hadoop classpath`