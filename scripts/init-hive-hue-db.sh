#!/bin/bash
set -e

# This script runs during the initial startup of the hive-postgres container.
# It ensures that both the 'metastore' (for Hive) and 'hue' (for Hue) 
# databases exist and have the correct permissions.

echo "==> Initializing Hive and Hue databases..."

psql -v ON_ERROR_STOP=1 --username "$POSTGRES_USER" --dbname "postgres" <<-EOSQL
    -- Create Hue database if it doesn't exist
    SELECT 'CREATE DATABASE hue'
    WHERE NOT EXISTS (SELECT FROM pg_database WHERE datname = 'hue')\gexec
    
    -- Ensure Hive user has permissions on both
    GRANT ALL PRIVILEGES ON DATABASE metastore TO hive;
    GRANT ALL PRIVILEGES ON DATABASE hue TO hive;
EOSQL

echo "==> Databases initialized."
