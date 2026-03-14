# Universidad / Institución
**Maestría en Inteligencia Artificial / Big Data**

**Materia:** Ecosistema Hadoop y Procesamiento Analítico
**Reporte Técnico de Proyecto:** Arquitectura y Aplicaciones de Hadoop en Big Data
**Alumno:** [Nombre del Alumno / starla-io]
**Fecha:** Marzo 2026

---

## 1. Introducción

Hadoop se ha consolidado como el estándar de la industria para el almacenamiento y procesamiento de grandes volúmenes de datos. Este reporte detalla la implementación de un clúster distribuido utilizando Docker, diseñado para transformar datos no estructurados en información accionable, permitiendo a las organizaciones escalar sus capacidades analíticas de manera eficiente y resiliente.

## 2. Objetivos

### 2.1 Objetivo General

Describir de manera técnica y detallada la arquitectura por capas de un ecosistema Hadoop, analizando el rol de cada instancia y evaluando sus aplicaciones prácticas dentro del dominio de Big Data.

### 2.2 Objetivos Particulares

- Identificar y detallar las funciones del sistema de archivos distribuido (HDFS).
- Analizar la gestión de recursos y orquestación realizada por YARN.
- Documentar el proceso de estructuración de datos mediante Hive y su persistencia en PostgreSQL.
- Evaluar el impacto de la herramienta Hue en la democratización del acceso a datos.
- Explorar casos de uso reales de Big Data, como el procesamiento de documentos no estructurados (PDFs).

## 3. Índice

1. [Introducción](#1-introducción)
2. [Objetivos](#2-objetivos)
   2.1 [Objetivo General](#21-objetivo-general)
   2.2 [Objetivos Particulares](#22-objetivos-particulares)
3. [Índice](#3-índice)
4. [Descripción Detallada de Capas e Instancias](#4-descripción-detallada-de-capas-e-instancias)
   4.1 [Capa de Almacenamiento (HDFS)](#41-capa-de-almacenamiento-hdfs)
   4.2 [Capa de Gestión de Recursos (YARN)](#42-capa-de-gestión-de-recursos-yarn)
   4.3 [Capa de Procesamiento (Hive)](#43-capa-de-procesamiento-hive)
   4.4 [Capa de Interacción (Hue)](#44-capa-de-interacción-hue)
5. [Proceso de Instalación y Configuración (Parte II)](#5-proceso-de-instalación-y-configuración-parte-ii)
6. [Aplicación Desarrollada: Ingestión de PDFs (Parte II)](#6-aplicación-desarrollada-ingestión-de-pdfs-parte-ii)
7. [Usos de la Herramienta en BIG DATA](#7-usos-de-la-herramienta-en-big-data)
8. [Conclusiones](#8-conclusiones)

---

## 4. Descripción Detallada de Capas e Instancias

El sistema se construye sobre un modelo de capas que separan el almacenamiento, la gestión de recursos y el análisis de datos. Cada capa está compuesta por instancias específicas que cumplen roles críticos. A continuación se presenta el diagrama general de la arquitectura:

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

    Rel(user, hue, "Accede vía Navegador", "HTTP/8889")
    Rel(hue, hiveserver2, "Envía queries SQL", "JDBC/HTTP (10001)")
    Rel(hue, namenode, "Explora archivos", "WebHDFS (9870)")
    Rel(hue, postgres, "Persistencia de usuario/sesión", "JDBC (5432)")
    Rel(hiveserver2, metastore, "Consulta esquema", "Thrift (9083)")
    Rel(hiveserver2, namenode, "Lectura/Escritura de datos", "RPC (8020)")
    Rel(metastore, postgres, "Almacena metadatos", "JDBC (5432)")
    Rel(namenode, datanode1, "Coordina bloques", "HDFS Protocol")
    Rel(namenode, datanode2, "Coordina bloques", "HDFS Protocol")
    Rel(rm, nm, "Asigna contenedores", "YARN Protocol")
    Rel(ingest_script, namenode, "Sube CSVs procesados", "Docker exec / HDFS CLI")
    Rel(ingest_script, hiveserver2, "Sincroniza tablas", "Beeline / JDBC")
```

### 4.1 Capa de Almacenamiento (HDFS - Hadoop Distributed File System)

Es la base del ecosistema, encargada de la persistencia de datos de forma distribuida y tolerante a fallos.

- **NameNode (`namenode`):** Es el "maestro" de la capa de almacenamiento. Gestiona los metadatos y la ubicación de los bloques de datos.
- **DataNodes (`datanode1`, `datanode2`):** Almacenan los bloques físicos de datos con un Factor de Replicación de 2, garantizando alta disponibilidad.

### 4.2 Capa de Gestión de Recursos (YARN - Yet Another Resource Negotiator)

Es el sistema operativo distribuido de Hadoop.

- **ResourceManager (`resourcemanager`):** Recibe las solicitudes de trabajos y asigna recursos (CPU/RAM) según la disponibilidad.
- **NodeManagers (`nodemanager1`, `nodemanager2`):** Lanzan y monitorean los contenedores de computación en cada nodo worker.

### 4.3 Capa de Procesamiento y Estructuración (Hive)

Permite aplicar una estructura de tabla (SQL) sobre datos en HDFS.

- **HiveServer2:** Motor que procesa las consultas HiveQL y las traduce a trabajos de ejecución en el clúster.
- **Metastore:** Servicio que almacena esquemas en una base de datos PostgreSQL externa para persistencia de metadatos.

### 4.4 Capa de Interacción (Hue)

- **Hue (`hue`):** Interfaz gráfica de usuario que permite explorar HDFS y ejecutar consultas SQL de forma visual.

---

## 5. Proceso de Instalación y Configuración (Parte II)

La implementación del clúster se realizó de forma contenerizada mediante el archivo [`docker-compose.yml`](../docker-compose.yml), definiendo una arquitectura de 7 servicios clave.

### 5.1 Requisitos y Preparación

Se requiere como mínimo Docker Engine 20.x, 4 GB de RAM y 5 GB de almacenamiento. El clúster se basa en una imagen personalizada definda en el [`Dockerfile`](../Dockerfile) con OpenJDK 8 y Hadoop 3.3.6.

### 5.2 Secuencia de Levantamiento

1. **Construcción de Imagen:** `docker compose build` compila la imagen con dependencias base.
2. **Orquestación:** `docker compose up -d` despliega los contenedores. Los `healthchecks` garantizan el orden estricto de inicio: *Namenode -> Datanodes -> ResourceManager -> NodeManagers*.
3. **Verificación:** Se utilizan comandos en terminal (e.g. `hdfs dfsadmin -report`) y la interfaz Hue para comprobar el estado y disponibilidad del volumen HDFS con Factor de Replicación 2.

---

## 6. Aplicación Desarrollada: Ingestión de PDFs (Parte II)

Para validar la arquitectura, diseñamos un flujo (pipeline) para transformar datos no estructurados (libros PDF) en información consultable, procesable de forma distribuida.

### 6.1 Extracción ETL en Python

Desarrollamos el script [`pdf_ingest.py`](../scripts/pdf_ingest.py) el cual, utilizando la librería `pdfminer.six`, itera dinámicamente sobre los documentos PDF extrayendo todo el texto página por página. Este script estructura la información en formato `.csv` separando explícitamente el documento y el contenido de la página.

### 6.2 Carga en HDFS y Consulta en Hive

Automatizado en el mismo flujo del script, el CSV normalizado se transfiere directamente al sistema de almacenamiento Hadoop HDFS bajo el directorio `/user/hive/warehouse/libros.db/contenido/`. 

Una vez en HDFS, el motor **Hive** mapea el contenido en su Metastore interactivo. Desde la interfaz gráfica **Hue**, un analista de datos puede ejecutar código SQL analítico masivo; por ejemplo:

```sql
-- Buscar concurrencia de palabras clave distribuidas en la biblioteca
SELECT titulo, pagina, texto
FROM libros.contenido
WHERE LOWER(texto) LIKE '%machine learning%'
ORDER BY titulo, pagina;
```

---

## 7. Usos de la Herramienta en BIG DATA

Hadoop permite abordar los pilares de Volumen, Velocidad y Variedad mediante los siguientes casos de uso:

- **Procesamiento de Datos No Estructurados:** Transformación de datos sin esquema (como reportes en PDF) en estructuras indexadas, facilitando la extracción masiva de texto.
- **Almacenamiento Económico y Escalable (Data Lakes):** Construcción de repositorios centrales robustos, que admiten escalado infinito horizontal.
- **Análisis Masivo de Datos:** Ejecución de inteligencia de negocios sobre clústers gigantes, útil para auditorías legales, análisis médico o investigación científica.
- **Democratización del Dato:** Gracias a Hive y Hue, el procesamiento distribuido (MapReduce/Tez) se convierte en consultas SQL simples para el usuario final, ocultando la complejidad subyacente de Java.

---

## 8. Conclusiones

La implementación de este clúster Hadoop demuestra que la arquitectura por capas ofrece una flexibilidad excepcional para manejar los retos del Big Data. El desacoplamiento estricto entre el almacenamiento físico en bloques (HDFS) y el modelo exploratorio (Hive/YARN) permite procesar desde pequeños lotes hasta repositorios inmensos de PDFs. La creación del flujo de ingesta automatizada, montada sobre una orquestación balanceada de Docker, certifica metodológicamente las ventajas de construir aplicaciones distribuidas analíticas, acercando a la empresa a verdaderas estrategias *Data-Driven*.
