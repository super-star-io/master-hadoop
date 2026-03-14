# Módulo 4: Administración del Cluster

> **Tiempo estimado:** ~3 horas  
> **Nivel:** Intermedio-Avanzado  
> **Prerequisito:** Módulos 1-3 completados

---

## 4.1 El Dashboard del Administrador

Las Web UIs son la herramienta principal de monitoreo:

| URL                    | Lo que comunica                                           |
| ---------------------- | --------------------------------------------------------- |
| http://localhost:9870  | Estado HDFS, DataNodes, espacio, bloques under-replicated |
| http://localhost:8088  | Jobs YARN activos/completados, recursos por nodo          |
| http://localhost:9864  | Actividad DataNode 1 (bloques, volúmenes)                 |
| http://localhost:9865  | Actividad DataNode 2                                      |
| http://localhost:19888 | Historial de jobs MapReduce con logs detallados           |

---

## 4.2 Monitoreo desde la Línea de Comandos

### Salud del cluster HDFS

```bash
# Reporte completo del cluster
docker exec namenode hdfs dfsadmin -report

# Versión resumida de lo importante
docker exec namenode bash -c "
    echo '=== RESUMEN DEL CLUSTER ==='
    hdfs dfsadmin -report 2>/dev/null | grep -E '(Configured|Present|DFS Remaining|Live datanodes|Dead datanodes|Hostname)'
"

# Solo estadísticas del filesystem
docker exec namenode hdfs dfs -df -h /

# Ver espacio por directorio (top 10 más grandes)
docker exec namenode bash -c "
    hdfs dfs -du -h / 2>/dev/null | sort -h -r | head -10
"
```

### Verificación de integridad

```bash
# Verificación completa del filesystem
docker exec namenode bash -c "
    hdfs fsck / 2>&1 | tail -15
"

# Buscar bloques problemáticos
docker exec namenode bash -c "
    echo '=== Bloques under-replicated ==='
    hdfs fsck / -list-corruptfileblocks 2>&1 | grep -v '^$'
    echo '=== Bloques corruptos ==='
    hdfs fsck / -files -blocks 2>&1 | grep -i corrupt | head -10 || echo 'Ninguno'
"
```

### Estado de YARN

```bash
# Estado de los nodos
docker exec namenode yarn node -list -all

# Métricas del cluster YARN (desde API REST del ResourceManager)
curl -s http://localhost:8088/ws/v1/cluster/metrics | python3 -m json.tool 2>/dev/null | \
    grep -E '(appsRunning|appsCompleted|availableMB|totalMB|allocatedMB)'

# Jobs del día de hoy
docker exec namenode yarn application -list -appStates ALL | tail -20
```

---

## 4.3 Logs: Dónde Están y Cómo Leerlos

### Logs de los servicios Hadoop

```bash
# Ver logs del NameNode (últimas 50 líneas)
docker logs namenode --tail 50

# Ver logs de un DataNode
docker logs datanode1 --tail 50

# Logs del ResourceManager
docker logs resourcemanager --tail 50

# Seguir los logs en tiempo real (Ctrl+C para salir)
docker logs -f namenode
```

### Logs de jobs MapReduce (YARN log aggregation)

```bash
# Listar todos los jobs pasados
docker exec namenode yarn application -list -appStates FINISHED 2>/dev/null | head -20

# Ver logs de un job específico (debes tener el application ID)
# docker exec namenode yarn logs -applicationId application_1708000000000_0001

# Ver logs del job más reciente
LAST_JOB=$(docker exec namenode yarn application -list -appStates ALL 2>/dev/null | \
    grep 'application_' | tail -1 | awk '{print $1}')
echo "Último job: $LAST_JOB"
if [ -n "$LAST_JOB" ]; then
    docker exec namenode yarn logs -applicationId $LAST_JOB 2>/dev/null | tail -50
fi
```

### Interpretar mensajes de error comunes

| Mensaje                                | Significado                        | Acción                                |
| -------------------------------------- | ---------------------------------- | ------------------------------------- |
| `Unable to load native-hadoop library` | Librería nativa ausente en Mac/ARM | Normal, usa Java fallback — ignóralo  |
| `Safe mode is ON`                      | NameNode en modo lectura           | `hdfs dfsadmin -safemode leave`       |
| `Connection refused: 8020`             | NameNode no responde               | `docker restart namenode`             |
| `No space left on device`              | DataNode lleno                     | Limpiar datos o agregar DataNode      |
| `Block not found`                      | Bloque corrupto o perdido          | `hdfs fsck / -list-corruptfileblocks` |

---

## 4.4 Mantenimiento: Operaciones del día a día

### Formatear una papelera de reciclaje (Trash)

Por defecto los archivos borrados van a `/user/<username>/.Trash/`. En modo operacional configura su retención:

```bash
docker exec namenode bash -c "
# Ver el contenido de la papelera
hdfs dfs -ls /user/root/.Trash/ 2>/dev/null || echo 'Papelera vacía'

# Vaciar la papelera (libera espacio real)
hdfs dfs -expunge

# Borrar un archivo saltando la papelera
hdfs dfs -rm -skipTrash /tmp/archivo_temporal.txt 2>/dev/null || echo 'Archivo no existe'
"
```

### Balanceo de datos entre DataNodes

Con el tiempo, un DataNode puede tener más datos que otro. El balanceador los distribuye equitativamente:

```bash
# Ver distribución actual
docker exec namenode bash -c "
    hdfs dfsadmin -report 2>/dev/null | grep -E '(Hostname|DFS Used%|DFS Remaining%)'
"

# Ejecutar el balanceador (porcentaje máximo de desbalance = 10%)
# docker exec namenode bash -c "hdfs balancer -threshold 10" &

# Ver estado del balanceador
# docker exec namenode hdfs balancer -query
```

### Decommission: Retirar un DataNode de forma segura

```bash
# En producción, nunca apagues un DataNode directamente — usa decommission:

# 1. Agregar el DataNode a la lista de exclusión
docker exec namenode bash -c "
    echo 'datanode1' > \$HADOOP_CONF_DIR/dfs.exclude
    hdfs dfsadmin -refreshNodes
    echo 'Decommission iniciado para datanode1'
    hdfs dfsadmin -report | grep -A5 'Hostname: datanode1'
"

# El estado pasará de Normal → Decommission In Progress → Decommissioned
# Cuando esté Decommissioned, puedes apagar el DataNode de forma segura

# 2. Cancelar el decommission (si cambias de opinión)
docker exec namenode bash -c "
    > \$HADOOP_CONF_DIR/dfs.exclude
    hdfs dfsadmin -refreshNodes
    echo 'Decommission cancelado'
"
```

---

## 4.5 Cuotas: Controlar el Uso del Espacio

```bash
docker exec -it namenode bash -c "
# ── QUOTA DE ESPACIO ────────────────────────────────────────────
# Limitar /logs a 1 GB de espacio
hdfs dfsadmin -setSpaceQuota 1g /logs

# Ver cuotas configuradas
hdfs dfs -count -q /logs

# ── QUOTA DE ARCHIVOS ───────────────────────────────────────────
# Limitar /tmp a máximo 100 archivos/directorios
hdfs dfsadmin -setQuota 100 /tmp 2>/dev/null || hdfs dfs -mkdir -p /tmp
hdfs dfsadmin -setQuota 100 /tmp

# Ver cuota de archivos
hdfs dfs -count -q /tmp

# ── ELIMINAR CUOTAS ─────────────────────────────────────────────
hdfs dfsadmin -clrSpaceQuota /logs
hdfs dfsadmin -clrQuota /tmp

echo 'Cuotas eliminadas'
"
```

---

## 4.6 Tuning: Optimización de Rendimiento

### Para el NameNode (en `config/hdfs-site.xml`)

```xml
<!-- Handler threads del NameNode — aumentar si hay muchos clientes -->
<property>
    <name>dfs.namenode.handler.count</name>
    <value>20</value>
</property>

<!-- Tiempo máximo de heartbeat de DataNode (ms) -->
<property>
    <name>dfs.namenode.heartbeat.recheck-interval</name>
    <value>300000</value>
</property>
```

### Para MapReduce (en `config/mapred-site.xml`)

```xml
<!-- Número de Mappers (aproximado): tamaño_input / dfs.blocksize -->
<!-- Número de Reducers: 0.95 * numero_nodos * containers_por_nodo -->

<!-- Especulative Execution: re-lanza tareas lentas en otro nodo -->
<property>
    <name>mapreduce.map.speculative</name>
    <value>true</value>
</property>
<property>
    <name>mapreduce.reduce.speculative</name>
    <value>true</value>
</property>

<!-- Usar compresión en el shuffle (reduce tráfico de red) -->
<property>
    <name>mapreduce.map.output.compress</name>
    <value>true</value>
</property>
```

### Para YARN (en `config/yarn-site.xml`)

```xml
<!-- Colas de scheduling para prioridades distintas -->
<property>
    <name>yarn.scheduler.capacity.root.queues</name>
    <value>default,priority</value>
</property>
```

---

## 4.7 Simulación: Ciclo Completo de Administración

```bash
docker exec -it namenode bash -c "
echo '=========================================='
echo ' REPORTE DE ADMINISTRACIÓN DEL CLUSTER'
echo '=========================================='
echo ''

echo '1. ESTADO GENERAL DEL CLUSTER'
echo '─────────────────────────────'
hdfs dfsadmin -report 2>/dev/null | grep -E '(Configured Capacity|Present Capacity|DFS Remaining|Live datanodes|Dead datanodes)'

echo ''
echo '2. INTEGRIDAD DEL FILESYSTEM'
echo '─────────────────────────────'
hdfs fsck / 2>&1 | grep -E '(Status|Total|FSCK ended)'

echo ''
echo '3. USO DE ESPACIO POR DIRECTORIO'
echo '─────────────────────────────────'
hdfs dfs -du -h / 2>/dev/null | sort -h -r | head -8

echo ''
echo '4. ESTADO DE LOS NODOS YARN'
echo '─────────────────────────────'
yarn node -list -all 2>/dev/null | grep -v '^$' | head -10

echo ''
echo '5. HISTORIAL DE JOBS'
echo '─────────────────────'
yarn application -list -appStates ALL 2>/dev/null | grep -v '^$' | tail -10 || echo 'Sin jobs previos'

echo ''
echo '==========================================='
echo ' FIN DEL REPORTE'
echo '==========================================='
"
```

---

## 4.8 Script de Healthcheck Personalizado

Guarda este script para monitoreo periódico:

```bash
# Crear script de healthcheck
docker exec namenode bash -c "
cat <<'BASH' > /tmp/healthcheck.sh
#!/bin/bash
echo '=== HADOOP CLUSTER HEALTH CHECK ==='
echo \"Fecha: \$(date)\"
echo ''

# HDFS
SAFE=\$(hdfs dfsadmin -safemode get 2>/dev/null | awk '{print \$NF}')
DATANODES=\$(hdfs dfsadmin -report 2>/dev/null | grep 'Live datanodes' | awk '{print \$3}' | tr -d '(')
SPACE=\$(hdfs dfs -df -h / 2>/dev/null | tail -1 | awk '{print \$4 \" libre de \" \$2}')

echo \"HDFS SafeMode: \$SAFE\"
echo \"HDFS Live DataNodes: \$DATANODES\"
echo \"HDFS Espacio: \$SPACE\"

# Integridad
STATUS=\$(hdfs fsck / 2>/dev/null | grep Status: | awk '{print \$2}')
echo \"HDFS Estado: \$STATUS\"

# YARN
NM=\$(yarn node -list -all 2>/dev/null | grep -c RUNNING || echo '0')
echo \"YARN NodeManagers activos: \$NM\"

echo ''
if [ \"\$SAFE\" = 'OFF' ] && [ \"\$DATANODES\" = '2)' ] && [ \"\$STATUS\" = 'HEALTHY' ]; then
    echo '✅ CLUSTER EN ESTADO ÓPTIMO'
else
    echo '⚠️  REVISAR ESTADO DEL CLUSTER'
fi
BASH
chmod +x /tmp/healthcheck.sh
bash /tmp/healthcheck.sh
"
```

---

## Resumen del Módulo 4

| Tarea                | Comando/Herramienta                   |
| -------------------- | ------------------------------------- |
| Reporte del cluster  | `hdfs dfsadmin -report`               |
| Verificar integridad | `hdfs fsck /`                         |
| Ver espacio          | `hdfs dfs -df -h /`                   |
| Logs en tiempo real  | `docker logs -f namenode`             |
| Balancear datos      | `hdfs balancer -threshold 10`         |
| Decommission seguro  | Editar `dfs.exclude` + `refreshNodes` |
| Cuotas de espacio    | `hdfs dfsadmin -setSpaceQuota`        |
| SafeMode             | `hdfs dfsadmin -safemode get/leave`   |

**→ Siguiente módulo:** [Módulo 5: Casos Avanzados](./modulo-05-casos-avanzados.md)
