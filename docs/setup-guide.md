# Guía de Configuración y Despliegue

## Requisitos Previos

| Herramienta             | Versión Mínima | Verificar                |
| ----------------------- | -------------- | ------------------------ |
| Docker Desktop / Engine | 20.x           | `docker --version`       |
| Docker Compose          | 2.x            | `docker compose version` |
| RAM disponible          | ≥ 4 GB         | —                        |
| Disco libre             | ≥ 5 GB         | —                        |

---

## Estructura del Proyecto

```
hadoop/
├── Dockerfile                  # Imagen base (OpenJDK 8 + Hadoop 3.3.6)
├── docker-compose.yml          # Orquestación de 7 servicios
├── scripts/
│   └── entrypoint.sh           # Script de inicio por rol (NODE_TYPE)
├── config/
│   ├── core-site.xml           # HDFS URI principal
│   ├── hdfs-site.xml           # Factor de replicación y rutas
│   ├── mapred-site.xml         # MapReduce sobre YARN
│   ├── yarn-site.xml           # ResourceManager y NodeManager
│   ├── workers                 # Lista de workers
│   └── hadoop-env.sh           # Variables de entorno Java
└── docs/                       # Esta carpeta
```

---

## Paso 1: Construir las Imágenes

> **Nota:** La primera build descarga Hadoop 3.3.6 (~600 MB). Puede tardar varios minutos.

```bash
cd /Users/starla-io/projects/hadoop
docker compose build
```

Para ver el progreso detallado:

```bash
docker compose build --progress=plain
```

---

## Paso 2: Iniciar el Cluster

```bash
docker compose up -d
```

El orden de inicio está garantizado por los `healthchecks`:

1. **namenode** → se inicia primero, formatea HDFS si es la primera vez
2. **datanode1**, **datanode2** → esperan a que namenode esté listo
3. **resourcemanager** → espera a que namenode esté listo
4. **nodemanager1**, **nodemanager2** → esperan a resourcemanager
5. **historyserver** → espera a resourcemanager

Para ver los logs de inicio en tiempo real:

```bash
docker compose logs -f
```

---

## Paso 3: Verificar el Cluster

### 3.1 Estado de los Contenedores

```bash
docker compose ps
```

Todos los servicios deben estar en **`running`**.

### 3.2 Verificar DataNodes (HDFS)

```bash
docker exec namenode hdfs dfsadmin -report
```

Debe mostrar **2 Live datanodes** con capacidad disponible.

### 3.3 Verificar el Sistema de Archivos HDFS

```bash
docker exec namenode hdfs dfs -ls /
```

### 3.4 Web UIs (desde el navegador)

| Servicio            | URL                    |
| ------------------- | ---------------------- |
| **NameNode**        | http://localhost:9870  |
| **ResourceManager** | http://localhost:8088  |
| **DataNode 1**      | http://localhost:9864  |
| **DataNode 2**      | http://localhost:9865  |
| **NodeManager 1**   | http://localhost:8042  |
| **NodeManager 2**   | http://localhost:8043  |
| **JobHistory**      | http://localhost:19888 |

---

## Paso 4: Test de Humo

```bash
# Crear un directorio en HDFS
docker exec namenode hdfs dfs -mkdir -p /user/root

# Subir un archivo de prueba
docker exec namenode bash -c "echo 'Hello Hadoop World from 2-node cluster' > /tmp/test.txt && hdfs dfs -put /tmp/test.txt /user/root/"

# Leer el archivo
docker exec namenode hdfs dfs -cat /user/root/test.txt

# Verificar replicación (debe mostrar replication=2)
docker exec namenode hdfs dfs -stat "%r" /user/root/test.txt
```

---

## Comandos de Gestión

### Parar el cluster (sin borrar datos)

```bash
docker compose stop
```

### Reiniciar el cluster

```bash
docker compose start
```

### Destruir todo (incluye volúmenes con datos)

```bash
docker compose down -v
```

### Ver logs de un servicio específico

```bash
docker compose logs -f namenode
docker compose logs -f datanode1
```

### Acceder a un contenedor

```bash
docker exec -it namenode bash
docker exec -it datanode1 bash
```

---

## Configuración de JAVA_HOME

Si el NameNode no inicia y aparece el error `JAVA_HOME is not set`, verifica:

```bash
docker exec namenode java -version
docker exec namenode echo $JAVA_HOME
```

El `hadoop-env.sh` ya configura `JAVA_HOME=/usr/local/openjdk-8`.
