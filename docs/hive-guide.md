# Apache Hive — Guía de Uso

**Hive 3.1.3** instalado sobre el cluster Hadoop 3.3.6.  
Permite hacer consultas tipo SQL sobre archivos en HDFS.

---

## Arquitectura

```
Beeline CLI ──► HiveServer2 (puerto 10000)
                     │
                     ├── Metastore (PostgreSQL en hive-postgres:5432)
                     │     Guarda esquemas, tablas, particiones
                     │
                     └── HDFS (namenode:8020)
                           Los datos reales viven aquí:
                           /user/hive/warehouse/<db>/<tabla>/
```

---

## Web UI

| Servicio    | URL                    |
| ----------- | ---------------------- |
| HiveServer2 | http://localhost:10002 |
| NameNode    | http://localhost:9870  |

---

## Conectarse con Beeline

```bash
# Abrir sesión interactiva
docker exec -it hiveserver2 beeline -u 'jdbc:hive2://localhost:10000'

# Ejecutar un comando directo
docker exec hiveserver2 beeline -u 'jdbc:hive2://localhost:10000' \
  -e 'SHOW DATABASES;'
```

---

## Comandos SQL básicos

```sql
-- Ver bases de datos
SHOW DATABASES;

-- Crear base de datos
CREATE DATABASE ventas;
USE ventas;

-- Ver tablas
SHOW TABLES;

-- Crear tabla sobre CSV en HDFS
CREATE TABLE productos (
  nombre STRING,
  precio DOUBLE,
  stock  INT
)
ROW FORMAT DELIMITED
FIELDS TERMINATED BY ','
STORED AS TEXTFILE;

-- Insertar datos directamente
INSERT INTO productos VALUES ('laptop', 1200.00, 50);

-- Cargar un archivo CSV que ya está en HDFS
LOAD DATA INPATH '/user/data/productos.csv' INTO TABLE productos;

-- Consultar con filtros y ordenamiento
SELECT nombre, precio, stock,
       (precio * stock) AS valor_inventario
FROM productos
WHERE precio > 100
ORDER BY valor_inventario DESC;

-- Agrupaciones
SELECT nombre, SUM(precio * stock) AS total
FROM productos
GROUP BY nombre;
```

---

## Cargar un archivo del host hacia Hive

```bash
# 1. Copiar CSV al contenedor
docker cp mi_archivo.csv hiveserver2:/tmp/mi_archivo.csv

# 2. Subir de contenedor a HDFS
docker exec hiveserver2 bash -c \
  "hdfs dfs -put /tmp/mi_archivo.csv /user/data/"

# 3. Crear tabla Hive apuntando al archivo en HDFS
docker exec hiveserver2 beeline -u 'jdbc:hive2://localhost:10000' -e "
CREATE TABLE mi_tabla (col1 STRING, col2 INT)
ROW FORMAT DELIMITED FIELDS TERMINATED BY ','
LOCATION 'hdfs://namenode:8020/user/data/';
"

# 4. Consultar directamente
docker exec hiveserver2 beeline -u 'jdbc:hive2://localhost:10000' \
  -e 'SELECT * FROM mi_tabla LIMIT 10;'
```

---

## Tablas externas — apuntar a datos existentes en HDFS

```sql
-- Tabla EXTERNAL: Hive no gestiona los datos, solo los lee
-- Los datos permanecen en HDFS aunque se elimine la tabla
CREATE EXTERNAL TABLE logs_externos (
  fecha  STRING,
  nivel  STRING,
  msg    STRING
)
ROW FORMAT DELIMITED
FIELDS TERMINATED BY '\t'
LOCATION 'hdfs://namenode:8020/user/logs/';

-- Útil para archivos ya cargados con comandos HDFS en módulos anteriores
SELECT nivel, COUNT(*) AS total
FROM logs_externos
GROUP BY nivel
ORDER BY total DESC;
```

---

## Verificar datos almacenados en HDFS

```bash
# Ver archivos en el warehouse de Hive
docker exec namenode hdfs dfs -ls /user/hive/warehouse/

# Ver contenido de una tabla
docker exec namenode hdfs dfs -ls /user/hive/warehouse/demo.db/ventas/

# Leer el archivo directamente (los datos son CSV en HDFS)
docker exec namenode hdfs dfs -cat /user/hive/warehouse/demo.db/ventas/*
```

---

## Gestionar el stack de Hive

```bash
# Estado de los contenedores Hive
docker compose ps | grep hive

# Iniciar solo los servicios Hive (si el cluster Hadoop ya está corriendo)
docker compose up -d hive-postgres hive-metastore hiveserver2

# Ver logs de HiveServer2
docker logs hiveserver2 -f

# Reiniciar HiveServer2
docker compose restart hiveserver2

# Detener solo Hive (sin afectar al cluster Hadoop)
docker compose stop hive-postgres hive-metastore hiveserver2
```

---

## Notas de configuración

| Parámetro                  | Valor         | Motivo                            |
| -------------------------- | ------------- | --------------------------------- |
| `hive.server2.enable.doAs` | `false`       | Evita proxyuser config en dev     |
| `hive.execution.engine`    | `mr`          | Usa YARN del cluster              |
| `hive.metastore.uris`      | _(embebido)_  | Hive conecta directo a PostgreSQL |
| Metastore DB               | PostgreSQL 16 | Más estable que Derby             |
| Auth tipo PostgreSQL       | `md5`         | Compatible con JDBC de Hive 3.1.x |
