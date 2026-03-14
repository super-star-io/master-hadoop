# Guía de Uso del Cluster

## Comandos HDFS

### Gestión de Directorios

```bash
# Listar contenido del directorio raíz
docker exec namenode hdfs dfs -ls /

# Crear un directorio
docker exec namenode hdfs dfs -mkdir -p /user/root/proyectos

# Ver uso de espacio
docker exec namenode hdfs dfs -du -h /

# Report del cluster (DataNodes, espacio)
docker exec namenode hdfs dfsadmin -report
```

### Gestión de Archivos

```bash
# Subir un archivo local al HDFS
docker exec -i namenode bash -c "cat > /tmp/datos.csv" < /ruta/local/datos.csv
docker exec namenode hdfs dfs -put /tmp/datos.csv /user/root/

# Descargar un archivo de HDFS al contenedor
docker exec namenode hdfs dfs -get /user/root/datos.csv /tmp/descargado.csv

# Ver contenido de un archivo
docker exec namenode hdfs dfs -cat /user/root/datos.csv

# Copiar dentro del HDFS
docker exec namenode hdfs dfs -cp /user/root/datos.csv /user/root/backup/

# Mover dentro del HDFS
docker exec namenode hdfs dfs -mv /user/root/temp /user/root/final

# Borrar un archivo
docker exec namenode hdfs dfs -rm /user/root/datos.csv

# Borrar un directorio recursivamente
docker exec namenode hdfs dfs -rm -r /user/root/proyectos
```

### Verificar Replicación

```bash
# Ver el factor de replicación de un archivo
docker exec namenode hdfs dfs -stat "%r" /user/root/datos.csv

# Ver info detallada de un bloque
docker exec namenode hdfs fsck /user/root/datos.csv -files -blocks -locations
```

---

## Ejecutar Jobs MapReduce

### WordCount (Ejemplo Incluido en Hadoop)

```bash
# 1. Preparar datos de entrada
docker exec namenode bash -c "
    hdfs dfs -mkdir -p /input
    echo 'Hadoop es un framework de big data para procesamiento distribuido' | hdfs dfs -put - /input/texto1.txt
    echo 'Docker permite ejecutar Hadoop en contenedores de forma sencilla' | hdfs dfs -put - /input/texto2.txt
"

# 2. Ejecutar WordCount
docker exec namenode bash -c "
    yarn jar \$HADOOP_HOME/share/hadoop/mapreduce/hadoop-mapreduce-examples-*.jar \
    wordcount /input /output_wc
"

# 3. Ver resultados
docker exec namenode hdfs dfs -cat /output_wc/part-r-00000
```

### Pi (Estimación de π con Monte Carlo)

```bash
docker exec namenode bash -c "
    yarn jar \$HADOOP_HOME/share/hadoop/mapreduce/hadoop-mapreduce-examples-*.jar \
    pi 4 1000
"
```

### TeraSort (Benchmark de Rendimiento)

```bash
# Generar 1 GB de datos (10 millones de filas de 100 bytes)
docker exec namenode bash -c "
    yarn jar \$HADOOP_HOME/share/hadoop/mapreduce/hadoop-mapreduce-examples-*.jar \
    teragen 10000000 /terasort/input
"

# Ordenar los datos
docker exec namenode bash -c "
    yarn jar \$HADOOP_HOME/share/hadoop/mapreduce/hadoop-mapreduce-examples-*.jar \
    terasort /terasort/input /terasort/output
"

# Validar el resultado
docker exec namenode bash -c "
    yarn jar \$HADOOP_HOME/share/hadoop/mapreduce/hadoop-mapreduce-examples-*.jar \
    teravalidate /terasort/output /terasort/report
"
```

---

## Monitorear Jobs YARN

```bash
# Ver todos los jobs
docker exec namenode yarn application -list -appStates ALL

# Ver logs de un job específico
docker exec namenode yarn logs -applicationId <application_id>

# Matar un job en ejecución
docker exec namenode yarn application -kill <application_id>

# Estado de los nodos YARN
docker exec namenode yarn node -list -all
```

---

## Operaciones de Administración HDFS

```bash
# Salir del modo seguro (si el NameNode está en safemode)
docker exec namenode hdfs dfsadmin -safemode leave

# Balancear los datos entre DataNodes
docker exec namenode hdfs balancer

# Verificar integridad del filesystem
docker exec namenode hdfs fsck / -files -blocks

# Ver estado del NameNode
docker exec namenode hdfs dfsadmin -report
```

---

## Acceso Directo via Shell

```bash
# Entrar al contenedor del NameNode
docker exec -it namenode bash

# Una vez dentro, todos los comandos Hadoop están disponibles:
hdfs dfs -ls /
yarn application -list
hadoop version
```
