#!/usr/bin/env bash
# Hadoop environment variables

export JAVA_HOME=/opt/java/openjdk
export HADOOP_HOME=/opt/hadoop
export HADOOP_CONF_DIR=${HADOOP_HOME}/etc/hadoop
export HADOOP_LOG_DIR=${HADOOP_HOME}/logs
export HADOOP_OS_TYPE=${HADOOP_OS_TYPE:-$(uname -s)}

# Heap sizes
export HADOOP_HEAPSIZE_MAX=512m
export HADOOP_NAMENODE_OPTS="-Xmx512m"
export HADOOP_DATANODE_OPTS="-Xmx512m"
