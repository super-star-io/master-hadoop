#!/bin/bash

# Utility script to completely wipe the Hadoop cluster state and start fresh.

echo "==> Stopping all Hadoop cluster containers..."
docker compose down

echo "==> Removing all persistent volumes (Face data, HDFS, Metastore, Hue)..."
docker volume rm hadoop_hadoop_namenode \
                 hadoop_hadoop_datanode1 \
                 hadoop_hadoop_datanode2 \
                 hadoop_hadoop_historyserver \
                 hadoop_hive_postgres \
                 hadoop_hue_data 2>/dev/null || true

echo "==> Cleanup complete. You can now run 'docker compose up -d' for a fresh start."
