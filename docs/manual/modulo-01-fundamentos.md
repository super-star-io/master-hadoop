# Módulo 1: Fundamentos de Hadoop

> **Tiempo estimado:** ~2 horas  
> **Nivel:** Principiante  
> **Prerequisito:** Cluster corriendo (`docker compose ps` → todos en `Up`)

---

## 1.1 ¿Qué es Hadoop y por qué existe?

Antes de los 2000s, los datos que generaban empresas como Google cabían en un servidor. Hacia 2003, eso ya no era posible. El problema tenía dos dimensiones:

- **Almacenamiento**: Un solo disco no alcanzaba
- **Procesamiento**: Una sola CPU tardaba días en analizar petabytes

Google publicó dos papers que cambiaron todo:

- **2003**: _The Google File System_ → inspiró **HDFS**
- **2004**: _MapReduce: Simplified Data Processing on Large Clusters_ → inspiró **MapReduce**

**Apache Hadoop** (2006) es la implementación open-source de esas ideas: un framework para **almacenar y procesar grandes volúmenes de datos** distribuyéndolos en múltiples máquinas baratas.

### El principio fundamental: "mover el código, no los datos"

En computación tradicional: los datos viajan al procesador.  
En Hadoop: el código de procesamiento viaja a donde están los datos.

```
❌ TRADICIONAL              ✅ HADOOP
[Datos] ──────────────→ [CPU]    [CPU] ──código──→ [Datos locales]
        (mucho tráfico)                 (poco tráfico)
```

---

## 1.2 Los 4 componentes principales

### 🏗️ HDFS — Hadoop Distributed File System

El sistema de archivos distribuido. Divide archivos grandes en **bloques de 128 MB** y los distribuye entre múltiples nodos, replicando cada bloque para tolerancia a fallos.

```
Archivo: datos.csv (512 MB)
                   ↓ dividir en bloques de 128 MB
┌─────────┐  ┌─────────┐  ┌─────────┐  ┌─────────┐
│ Bloque1 │  │ Bloque2 │  │ Bloque3 │  │ Bloque4 │
│ 128 MB  │  │ 128 MB  │  │ 128 MB  │  │ 128 MB  │
└────┬────┘  └────┬────┘  └────┬────┘  └────┬────┘
     │             │             │             │
     ↓ replicar (factor=2)       │             │
[DataNode1] [DataNode2] [DataNode1] [DataNode2] ...
[DataNode2] [DataNode1]
```

**Componentes HDFS:**

- **NameNode**: el "director de orquesta" — guarda los metadatos (dónde está cada bloque)
- **DataNode**: los "almacenes" — guardan los bloques físicamente

### ⚙️ MapReduce — El Motor de Procesamiento

Paradigma de programación en dos fases:

1. **MAP**: Procesar cada bloque en paralelo, produciendo pares clave-valor
2. **REDUCE**: Agregar todos los resultados parciales en un resultado final

```
Ejemplo: contar palabras en 1 millón de documentos

FASE MAP (paralela en cada DataNode):
  "hello world" → [("hello",1), ("world",1)]
  "hello hadoop" → [("hello",1), ("hadoop",1)]

FASE SHUFFLE (automático):
  Agrupa por clave: hello→[1,1], world→[1], hadoop→[1]

FASE REDUCE (paralela):
  hello→[1,1] → ("hello", 2)
  world→[1]   → ("world", 1)
  hadoop→[1]  → ("hadoop", 1)
```

### 🎯 YARN — Yet Another Resource Negotiator

El "sistema operativo" del cluster. Gestiona **quién usa qué recursos** (CPU, memoria) en cada nodo. Sin YARN, dos jobs podrían pelearse por los mismos recursos.

- **ResourceManager**: decide qué jobs corren y dónde
- **NodeManager**: ejecuta las tareas en cada nodo
- **ApplicationMaster**: coordina un job específico (uno por job)

### 🔧 Common — Utilidades Compartidas

Librerías y herramientas que usan los otros tres componentes.

---

## 1.3 El ecosistema Hadoop

Hadoop no está solo. Es la base de un ecosistema enorme:

```
┌────────────────────────────────────────────────────────┐
│                    APLICACIONES                         │
│  Hive (SQL)  │  Pig (scripts)  │  Spark (in-memory)    │
├──────────────┴─────────────────┴───────────────────────┤
│              PROCESAMIENTO                              │
│           MapReduce / YARN / Spark                      │
├────────────────────────────────────────────────────────┤
│              ALMACENAMIENTO                             │
│               HDFS / HBase                              │
├────────────────────────────────────────────────────────┤
│         COORDINACIÓN Y SERVICIOS                        │
│   ZooKeeper │ Oozie │ Sqoop │ Flume │ Kafka            │
└────────────────────────────────────────────────────────┘
```

En este cluster tienes instalado **Hadoop puro** (HDFS + MapReduce + YARN). Los otras herramientas se pueden instalar encima.

---

## 1.4 Tu Cluster en Concreto

Conectemos la teoría con lo que tienes corriendo:

```bash
# Entra al NameNode
docker exec -it namenode bash
```

### Verificar la versión de Hadoop

```bash
hadoop version
```

Salida esperada:

```
Hadoop 3.3.6
Source code repository https://github.com/apache/hadoop ...
```

### Ver todos los procesos Hadoop activos

```bash
jps
```

En el NameNode verás:

```
PID NameNode
PID Jps
```

En un DataNode:

```bash
docker exec datanode1 jps
```

```
PID DataNode
PID Jps
```

### Ver la arquitectura de tu cluster en tiempo real

Abre http://localhost:9870 — verás el dashboard del NameNode con:

- **Summary**: Capacidad total, usada, disponible
- **Datanodes**: tus 2 DataNodes con estado
- **Startup Progress**: proceso de inicialización

---

## 1.5 Conceptos Clave de HDFS

### Bloques y Replicación

```bash
# Crear un archivo de prueba y subirlo a HDFS
docker exec -it namenode bash -c "
    dd if=/dev/urandom bs=1M count=10 2>/dev/null | base64 > /tmp/archivo10mb.txt
    hdfs dfs -mkdir -p /datos/prueba
    hdfs dfs -put /tmp/archivo10mb.txt /datos/prueba/
    echo '--- Info del archivo en HDFS ---'
    hdfs dfs -ls /datos/prueba/
    echo '--- Factor de replicación ---'
    hdfs dfs -stat '%r bloques replicados' /datos/prueba/archivo10mb.txt
"
```

### Verificar dónde están los bloques físicamente

```bash
docker exec namenode bash -c "
    hdfs fsck /datos/prueba/archivo10mb.txt -files -blocks -locations 2>&1 | grep -E '(Block|DataNode|Replication)'
"
```

Verás que el bloque está en **ambos DataNodes** — eso es la replicación en acción.

---

## 1.6 El NameNode: punto crítico de falla

Una debilidad histórica de Hadoop: el NameNode es un **Single Point of Failure (SPOF)**. Si muere, pierdes acceso a todos los datos (los datos siguen en los DataNodes pero nadie sabe dónde están).

Soluciones:

- **Hadoop 1.x**: solo SecondaryNameNode (checkpoint periódico, no HA)
- **Hadoop 2.x+**: **NameNode HA** con ZooKeeper (Active + Standby)
- **Tu cluster actual**: un solo NameNode (apropiado para desarrollo/aprendizaje)

---

## 1.7 Ejercicio de Cierre: Exploración Libre

```bash
# 1. Ver la configuración del cluster
docker exec namenode hdfs getconf -confKey dfs.replication
docker exec namenode hdfs getconf -confKey fs.defaultFS

# 2. Ver el espacio del cluster
docker exec namenode hdfs dfs -df -h /

# 3. Ver todos los DataNodes registrados
docker exec namenode hdfs dfsadmin -report | grep -E "(Name:|Hostname:|Live)"

# 4. Ver los logs del NameNode (últimas 20 líneas)
docker exec namenode tail -20 /opt/hadoop/logs/hadoop--namenode-namenode.log 2>/dev/null || \
docker logs namenode --tail 20
```

---

## Resumen del Módulo 1

| Concepto        | Recordatorio                                                               |
| --------------- | -------------------------------------------------------------------------- |
| **HDFS**        | Sistema de archivos distribuido — divide archivos en bloques y los replica |
| **NameNode**    | Guarda metadatos (dónde está cada bloque). Punto crítico.                  |
| **DataNode**    | Almacena los bloques físicamente. Tolera fallos individuales.              |
| **MapReduce**   | Paradigma Map → Shuffle → Reduce para procesamiento paralelo               |
| **YARN**        | Gestor de recursos del cluster                                             |
| **Replicación** | Por defecto 3x (en tu cluster: 2x). Tolerancia a fallos.                   |

**→ Siguiente módulo:** [Módulo 2: HDFS a Fondo](./modulo-02-hdfs.md)
