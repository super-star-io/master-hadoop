# Arquitectura del Cluster Hadoop

## Resumen

El cluster está compuesto por **7 contenedores Docker** que implementan todos los componentes de Hadoop 3.3.6: el sistema de archivos distribuido (HDFS), el gestor de recursos (YARN) y el servidor de historial de trabajos (JobHistory).

---

## Diagrama de Arquitectura

```
┌─────────────────────────────── hadoop_network ──────────────────────────────────┐
│                                                                                  │
│   ┌──────────────────┐       ┌──────────────────┐  ┌──────────────────┐        │
│   │    NAMENODE       │       │    DATANODE 1     │  │    DATANODE 2    │        │
│   │ (HDFS Master)     │◄──────│  (HDFS Worker)   │  │  (HDFS Worker)  │        │
│   │                   │◄──────│                   │  │                  │        │
│   │  Port: 9870 (UI)  │       │  Port: 9864 (UI)  │  │  Port: 9865(UI)  │        │
│   │  Port: 8020 (RPC) │       └──────────────────┘  └──────────────────┘        │
│   └──────────────────┘                                                           │
│           │                                                                      │
│           │                                                                      │
│   ┌───────▼──────────┐       ┌──────────────────┐  ┌──────────────────┐        │
│   │ RESOURCE MANAGER  │       │  NODE MANAGER 1  │  │  NODE MANAGER 2  │        │
│   │  (YARN Master)    │◄──────│  (YARN Worker)   │  │  (YARN Worker)  │        │
│   │                   │◄──────│                   │  │                  │        │
│   │  Port: 8088 (UI)  │       │  Port: 8042 (UI) │  │  Port: 8043(UI)  │        │
│   │  Port: 8032 (RPC) │       └──────────────────┘  └──────────────────┘        │
│   └───────────────────┘                                                          │
│                                                                                  │
│   ┌──────────────────┐                                                           │
│   │ HISTORY SERVER    │                                                           │
│   │ (MapReduce Logs)  │                                                           │
│   │  Port: 19888(UI)  │                                                           │
│   └──────────────────┘                                                           │
└──────────────────────────────────────────────────────────────────────────────────┘
```

---

## Componentes

### HDFS (Hadoop Distributed File System)

| Componente     | Container   | Rol                                                            | Puertos               |
| -------------- | ----------- | -------------------------------------------------------------- | --------------------- |
| **NameNode**   | `namenode`  | Master HDFS. Gestiona el namespace y los metadatos de bloques. | 9870 (UI), 8020 (RPC) |
| **DataNode 1** | `datanode1` | Worker. Almacena bloques de datos físicamente.                 | 9864 (UI)             |
| **DataNode 2** | `datanode2` | Worker. Almacena bloques de datos físicamente.                 | 9865 (UI)             |

**Replicación**: Factor = **2**. Cada bloque de datos se almacena en ambos DataNodes, tolerando la falla de un nodo sin pérdida de datos.

**Tamaño de bloque**: 128 MB (estándar Hadoop).

### YARN (Yet Another Resource Negotiator)

| Componente          | Container         | Rol                                                      | Puertos               |
| ------------------- | ----------------- | -------------------------------------------------------- | --------------------- |
| **ResourceManager** | `resourcemanager` | Master YARN. Asigna recursos del cluster a los trabajos. | 8088 (UI), 8032 (RPC) |
| **NodeManager 1**   | `nodemanager1`    | Worker. Gestiona recursos en datanode1.                  | 8042 (UI)             |
| **NodeManager 2**   | `nodemanager2`    | Worker. Gestiona recursos en datanode2.                  | 8043 (UI)             |

### Otros

| Componente            | Container       | Rol                                              | Puertos    |
| --------------------- | --------------- | ------------------------------------------------ | ---------- |
| **JobHistory Server** | `historyserver` | Almacena logs de trabajos MapReduce completados. | 19888 (UI) |

---

## Flujo de Datos

### Escritura en HDFS

```
Cliente → NameNode (solicita bloque)
        → DataNode1 (escribe bloque)
        → DataNode2 (replica bloque automáticamente)
```

### Ejecución de Job MapReduce

```
Cliente → ResourceManager (solicita recursos)
        → NodeManager1 + NodeManager2 (ejecutan map/reduce tasks)
        → HDFS (lee input, escribe output)
        → HistoryServer (registra métricas del job)
```

---

## Configuración de Red

Todos los contenedores pertenecen a la red Docker `hadoop_network` (bridge). La resolución de nombres usa los hostnames de Docker (`namenode`, `datanode1`, `datanode2`, etc.) que están definidos en todos los archivos de configuración XML.

---

## Volúmenes Persistentes

| Volumen                | Montaje                 | Contenido                         |
| ---------------------- | ----------------------- | --------------------------------- |
| `hadoop_namenode`      | `/hadoop/dfs/name`      | Metadatos HDFS (FSImage, EditLog) |
| `hadoop_datanode1`     | `/hadoop/dfs/data`      | Bloques de datos (DataNode 1)     |
| `hadoop_datanode2`     | `/hadoop/dfs/data`      | Bloques de datos (DataNode 2)     |
| `hadoop_historyserver` | `/hadoop/yarn/timeline` | Logs de jobs completados          |

---

## Archivos de Configuración

| Archivo                  | Propósito                                                    |
| ------------------------ | ------------------------------------------------------------ |
| `config/core-site.xml`   | FS default URI (`hdfs://namenode:8020`), directorio temporal |
| `config/hdfs-site.xml`   | Factor de replicación (2), rutas de datos, permisos          |
| `config/mapred-site.xml` | Framework YARN, configuración del HistoryServer              |
| `config/yarn-site.xml`   | ResourceManager, NodeManager, shuffle service                |
| `config/workers`         | Lista de nodos worker (`datanode1`, `datanode2`)             |
| `config/hadoop-env.sh`   | Variables de entorno (JAVA_HOME, heap sizes)                 |

# Arquitectura del Sistema (C4 Model)

Este documento describe la arquitectura técnica del clúster de Hadoop, Hive y Hue utilizando el modelo C4 para visualizar la jerarquia y las interacciones entre los contenedores.

## Diagrama de Contenedores (Nivel 2)

```mermaid
C4Container
    title Diagrama de Contenedores - Clúster Hadoop Multi-servicio

    Person(user, "Usuario / Analista", "Ejecuta consultas SQL y explora archivos.")

    System_Boundary(cluster, "Ecosistema Hadoop & Hive") {

        Container(hue, "Hue", "Python/Django", "Interface web (Editor SQL, Explorador de HDFS).")

        System_Boundary(hive_layer, "Capa de Hive") {
            Container(hiveserver2, "HiveServer2", "Java", "Motor distribuido de SQL (Thrift/HTTP).")
            Container(metastore, "Hive Metastore", "Java", "Gestiona los metadatos de tablas y esquemas.")
            ContainerDb(postgres, "PostgreSQL", "RDBMS", "Almacén persistente de metadatos (Hive y Hue).")
        }

        System_Boundary(hdfs_layer, "Capa de Almacenamiento (HDFS)") {
            Container(namenode, "NameNode", "Java", "Master de HDFS - Gestiona el espacio de nombres.")
            Container(datanode1, "DataNode 1", "Java", "Worker de HDFS - Almacena bloques de datos.")
            Container(datanode2, "DataNode 2", "Java", "Worker de HDFS - Almacena bloques de datos.")
        }

        System_Boundary(yarn_layer, "Capa de Cómputo (YARN)") {
            Container(rm, "ResourceManager", "Java", "Orquestador de recursos del clúster.")
            Container(nm, "NodeManager", "Java", "Gestiona recursos en los nodos worker.")
        }
    }

    System_Boundary(external, "Herramientas de Ingesta") {
        Container(ingest_script, "pdf_ingest.py", "Python", "Extrae texto de PDFs y lo sube a HDFS.")
    }

    %% Relaciones de Usuario
    Rel(user, hue, "Accede vía Navegador", "HTTP/8889")

    %% Relaciones de Hue
    Rel(hue, hiveserver2, "Envía queries SQL", "JDBC/HTTP (10001)")
    Rel(hue, namenode, "Explora archivos", "WebHDFS (9870)")
    Rel(hue, postgres, "Persistencia de usuario/sesión", "JDBC (5432)")

    %% Relaciones de Hive
    Rel(hiveserver2, metastore, "Consulta esquema", "Thrift (9083)")
    Rel(hiveserver2, namenode, "Lectura/Escritura de datos", "RPC (8020)")
    Rel(metastore, postgres, "Almacena metadatos", "JDBC (5432)")

    %% Relaciones de HDFS
    Rel(namenode, datanode1, "Coordina bloques", "HDFS Protocol")
    Rel(namenode, datanode2, "Coordina bloques", "HDFS Protocol")

    %% Relaciones de YARN
    Rel(rm, nm, "Asigna contenedores", "YARN Protocol")

    %% Ingesta
    Rel(ingest_script, namenode, "Sube CSVs procesados", "Docker exec / HDFS CLI")
    Rel(ingest_script, hiveserver2, "Sincroniza tablas", "Beeline / JDBC")
```

## Guía Paso a Paso para Leer el Diagrama

Para entender cómo funciona este sistema "mondata", sigamos el flujo como si leyéramos el mapa de afuera hacia adentro:

### 1. El Punto de Entrada (Actores)

- **Usuario / Analista**: Es la persona que inicia todo. No interactúa directamente con los servidores negros o terminales, sino que usa su navegador para entrar a **Hue**.
- **pdf_ingest.py**: Es nuestro "operador automático". Trabaja en segundo plano (fuera del clúster principal) preparando los datos.

### 2. La Puerta de Enlace: Hue

- **Hue** actúa como el centro de mando. Cuando el usuario entra, Hue se comunica con tres lugares:
  - **Postgres**: Para saber quién es el usuario y qué consultas ha guardado.
  - **HiveServer2**: Para enviarle las consultas SQL que el usuario escribe.
  - **NameNode**: Para mostrarle al usuario la lista de archivos en HDFS (como un explorador de Windows/Mac).

### 3. El Cerebro de los Datos: Capa de Hive

- Cuando **HiveServer2** recibe una instrucción (ej: "Sácame el texto de este libro"), no sabe dónde está guardado el archivo.
- Le pregunta al **Hive Metastore**, el cual consulta a la base de datos **Postgres** (donde está el mapa de las tablas).
- Una vez que sabe qué archivos buscar, le pide permiso al **NameNode** para leerlos.

### 4. El Corazón del Almacenamiento: Capa de HDFS

- **NameNode**: Es el jefe de almacén. No tiene los libros, pero tiene las "llaves" y sabe en qué estante está cada página.
- **DataNodes (1 y 2)**: Son los estantes físicos. Aquí es donde realmente viven los archivos CSV convertidos. Como tenemos dos, si uno se apaga, el otro tiene la copia exacta.

### 5. El Motor de Carga: Proceso de Ingesta

- El script **pdf_ingest.py** hace el trabajo sucio:
  1.  Toma un PDF.
  2.  Lo "mastica" y lo vuelve texto (CSV).
  3.  Se lo entrega al **NameNode** para que lo guarde en los **DataNodes**.
  4.  Finalmente, le "avisa" a **HiveServer2** que ya hay nuevos datos listos para ser consultados.

### 6. Orquestación: Capa de YARN

- Aunque es invisible para el usuario, el **ResourceManager** y los **NodeManagers** están trabajando debajo. Si una consulta es muy grande, ellos deciden cuánta RAM y CPU asignar para que la búsqueda sea rápida y no colapse el sistema.

## Flujo de Datos Principal

1.  **Ingesta**: El script `pdf_ingest.py` lee archivos PDF locales, los convierte a CSV y los deposita en un directorio específico de HDFS manejado por el **NameNode**.
2.  **Registro**: El script notifica a **HiveServer2** (vía Beeline) para asegurar que la tabla `libros.contenido` esté correctamente vinculada a la nueva ruta en HDFS.
3.  **Consulta**: El **Usuario** accede a **Hue**, escribe una consulta SQL que es procesada por **HiveServer2**. Éste solicita los metadatos al **Metastore** (que reside en **Postgres**) y finalmente lee los datos brutos de los **DataNodes**.
