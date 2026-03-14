# Troubleshooting

## Problemas al Construir la Imagen

### Error: `wget` no puede descargar Hadoop

**Síntoma:** `ERROR: cannot verify archive.apache.org's certificate`

**Solución:** Agrega `--no-check-certificate` en el `Dockerfile`:

```dockerfile
RUN wget --no-check-certificate https://archive.apache.org/dist/...
```

---

## Problemas al Iniciar el Cluster

### El NameNode no arranca (JAVA_HOME not set)

**Síntoma:** `Error: JAVA_HOME is not set and could not be found.`

**Diagnóstico:**

```bash
docker exec namenode env | grep JAVA
```

**Solución:** Verificar que `config/hadoop-env.sh` tiene `export JAVA_HOME=/usr/local/openjdk-8`.

---

### El DataNode no se conecta al NameNode

**Síntoma:** `hdfs dfsadmin -report` muestra 0 Live datanodes.

**Diagnóstico:**

```bash
docker compose logs datanode1 | tail -30
docker exec namenode hdfs dfsadmin -report
```

**Causas comunes:**

1. **NameNode todavía en SafeMode** → Esperar 1-2 minutos o forzar: `docker exec namenode hdfs dfsadmin -safemode leave`
2. **Versión incompatible del clusterID** → Los volúmenes tienen datos de una build anterior. Solución:
   ```bash
   docker compose down -v   # Borra volúmenes
   docker compose up -d     # Reinicia fresco
   ```

---

### Error: "Incompatible clusterIDs"

**Síntoma:** `Datanode denied communication with namenode because the registered datanode's clusterID ... doesn't match`

**Causa:** El volumen del DataNode tiene datos de un NameNode formateado anteriormente.

**Solución:**

```bash
docker compose down -v
docker compose up -d
```

> ⚠️ Esto borra todos los datos en HDFS. Solo usar en entornos de desarrollo.

---

### NameNode queda en SafeMode indefinidamente

**Síntoma:** `org.apache.hadoop.hdfs.server.namenode.SafeModeException: Cannot create directory ... Name node is in safe mode.`

**Solución:**

```bash
docker exec namenode hdfs dfsadmin -safemode get     # Ver estado
docker exec namenode hdfs dfsadmin -safemode leave    # Forzar salida
```

---

## Problemas con YARN

### ResourceManager no inicia

**Diagnóstico:**

```bash
docker compose logs resourcemanager | tail -40
```

**Causa común:** Espera al NameNode. El healthcheck debería garantizarlo, pero si falla:

```bash
docker compose restart resourcemanager
```

---

### NodeManager en estado UNHEALTHY

**Síntoma:** En http://localhost:8088 el nodo aparece como `UNHEALTHY`.

**Causa:** Disco lleno o virtual memory check fallando.

**Solución para virtual memory** (ya configurado en `yarn-site.xml`):

```xml
<property>
    <name>yarn.nodemanager.vmem-check-enabled</name>
    <value>false</value>
</property>
```

**Solución para disco:**

```bash
docker system prune -f   # Limpiar recursos Docker no usados
```

---

## Problemas con Jobs MapReduce

### Job falla con `Killed` sin error claro

**Causa:** Memoria insuficiente para los containers.

**Diagnóstico:**

```bash
docker exec namenode yarn application -status <app_id>
docker exec namenode yarn logs -applicationId <app_id>
```

**Solución:** Reducir el uso de memoria en `yarn-site.xml`:

```xml
<property>
    <name>yarn.nodemanager.resource.memory-mb</name>
    <value>1536</value>   <!-- bajar de 2048 a 1536 -->
</property>
```

---

## Comandos de Diagnóstico General

```bash
# Estado de todos los contenedores
docker compose ps

# Logs de todos los servicios
docker compose logs --tail=50

# Logs de un servicio específico
docker compose logs -f namenode

# Espacio en disco de los volúmenes
docker system df -v

# Reiniciar solo un servicio sin afectar los demás
docker compose restart datanode1

# Verificar red Docker
docker network inspect hadoop_network

# Ver procesos dentro de un contenedor
docker exec namenode jps
```

---

## Reseteo Completo

Si el cluster está en un estado inconsistente:

```bash
# Parar y borrar todo (contenedores + volúmenes + red)
docker compose down -v --remove-orphans

# Opcional: borrar la imagen cacheada
docker rmi hadoop-namenode hadoop-datanode1 2>/dev/null || true

# Reconstruir e iniciar desde cero
docker compose build --no-cache
docker compose up -d
```
