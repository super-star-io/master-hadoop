#!/usr/bin/env bash
set -e

# -------------------------------------------------------
# Hadoop Cluster Entrypoint
# NODE_TYPE controls the role of this container:
#   namenode | datanode | resourcemanager | nodemanager | historyserver
# -------------------------------------------------------

echo "==> Starting Hadoop node as: ${NODE_TYPE}"

# Start SSH daemon (needed for Hadoop scripts inter-node communication)
service ssh start

# Allow namenode time to start before datanodes connect
# (handled by healthchecks in docker-compose, but extra safety)
wait_for_namenode() {
    echo "==> Waiting for NameNode to be ready..."
    until hdfs dfs -ls / >/dev/null 2>&1; do
        echo "   NameNode not ready, retrying in 3s..."
        sleep 3
    done
    echo "==> NameNode is ready."
}

case "${NODE_TYPE}" in

  namenode)
    echo "==> Initializing NameNode..."
    # Format the filesystem only on first run (no 'current' directory yet)
    if [ ! -d "/hadoop/dfs/name/current" ]; then
        echo "==> Formatting HDFS NameNode for the first time..."
        hdfs namenode -format -force -nonInteractive
    fi
    echo "==> Starting NameNode..."
    exec hdfs namenode
    ;;

  datanode)
    echo "==> Starting DataNode..."
    wait_for_namenode
    exec hdfs datanode
    ;;

  resourcemanager)
    echo "==> Starting ResourceManager..."
    exec yarn resourcemanager
    ;;

  nodemanager)
    echo "==> Starting NodeManager..."
    exec yarn nodemanager
    ;;

  historyserver)
    echo "==> Starting MapReduce JobHistory Server..."
    # Create timeline directory
    hdfs dfs -mkdir -p /hadoop/yarn/timeline 2>/dev/null || true
    hdfs dfs -chmod -R 1777 /hadoop/yarn/timeline 2>/dev/null || true
    exec mapred historyserver
    ;;

  *)
    echo "ERROR: Unknown NODE_TYPE='${NODE_TYPE}'. Must be one of:"
    echo "  namenode | datanode | resourcemanager | nodemanager | historyserver"
    exit 1
    ;;

esac
