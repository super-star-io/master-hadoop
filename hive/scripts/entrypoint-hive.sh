#!/bin/bash
set -e

HIVE_HOME=${HIVE_HOME:-/opt/hive}
HADOOP_HOME=${HADOOP_HOME:-/opt/hadoop}
ROLE=${HIVE_ROLE:-metastore}

echo "=== Hive Entrypoint: Starting role '${ROLE}' ==="

# Wait for NameNode to be reachable
echo "Waiting for NameNode (namenode:8020)..."
until nc -z namenode 8020 2>/dev/null; do
    echo "  NameNode not ready, waiting 5s..."
    sleep 5
done
echo "NameNode is reachable."

# Wait for PostgreSQL to be ready (needed by both metastore init and hiveserver2)
echo "Waiting for PostgreSQL (hive-postgres:5432)..."
until nc -z hive-postgres 5432 2>/dev/null; do
    echo "  PostgreSQL not ready, waiting 5s..."
    sleep 5
done
echo "PostgreSQL is ready."

if [ "$ROLE" = "metastore" ]; then
    # ── Initialize HDFS directories for Hive ─────────────────────────
    echo "Creating HDFS directories for Hive..."
    ${HADOOP_HOME}/bin/hdfs dfs -mkdir -p /user/hive/warehouse 2>/dev/null || true
    ${HADOOP_HOME}/bin/hdfs dfs -mkdir -p /tmp/hive 2>/dev/null || true
    ${HADOOP_HOME}/bin/hdfs dfs -chmod g+w /user/hive/warehouse 2>/dev/null || true
    ${HADOOP_HOME}/bin/hdfs dfs -chmod 777 /tmp/hive 2>/dev/null || true
    ${HADOOP_HOME}/bin/hdfs dfs -chmod 777 /user/hive/warehouse 2>/dev/null || true
    echo "HDFS directories ready."

    # ── Initialize Hive Metastore Schema ─────────────────────────────
    echo "Initializing Hive Metastore schema in PostgreSQL..."
    ${HIVE_HOME}/bin/schematool -initSchema -dbType postgres 2>&1 | tail -5 || \
        echo "Schema may already exist, continuing..."

    # ── Start Hive Metastore Thrift Server ───────────────────────────
    echo "Starting Hive Metastore on port 9083..."
    exec ${HIVE_HOME}/bin/hive --service metastore

elif [ "$ROLE" = "hiveserver2" ]; then
    # ── Initialize HDFS directories for Hive ─────────────────────────
    echo "Creating HDFS directories for Hive..."
    ${HADOOP_HOME}/bin/hdfs dfs -mkdir -p /user/hive/warehouse 2>/dev/null || true
    ${HADOOP_HOME}/bin/hdfs dfs -mkdir -p /tmp/hive 2>/dev/null || true
    ${HADOOP_HOME}/bin/hdfs dfs -chmod 777 /user/hive/warehouse 2>/dev/null || true
    ${HADOOP_HOME}/bin/hdfs dfs -chmod 777 /tmp/hive 2>/dev/null || true

    # ── Initialize Hive Metastore Schema (embedded mode — direct to PG) ─
    echo "Initializing/upgrading Hive Metastore schema in PostgreSQL..."
    ${HIVE_HOME}/bin/schematool -initSchema -dbType postgres 2>&1 | tail -5 || \
        echo "Schema may already exist, continuing..."

    # ── Start HiveServer2 (embedded metastore, connects directly to PG) ─
    echo "Starting HiveServer2 on port 10000 (Thrift) and 10002 (Web UI)..."
    exec ${HIVE_HOME}/bin/hiveserver2

else
    echo "ERROR: Unknown HIVE_ROLE: '${ROLE}'. Use 'metastore' or 'hiveserver2'."
    exit 1
fi
