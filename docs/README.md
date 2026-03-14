# Hadoop 2-Node Cluster — Documentación

Bienvenido a la documentación del cluster Hadoop 3.3.6 en Docker.

## Índice

| Documento                                      | Descripción                                                             |
| ---------------------------------------------- | ----------------------------------------------------------------------- |
| [📚 **Manual de Experto**](./manual/README.md) | **Ruta de aprendizaje completa: de principiante a experto (5 módulos)** |
| [hive-guide.md](./hive-guide.md)               | Apache Hive 3.1.3 — consultas SQL sobre HDFS con Beeline                |
| [pdf-ingesta.md](./pdf-ingesta.md)             | Ingestión de PDFs → HDFS → Hive y consultas SQL sobre libros            |
| [architecture.md](./architecture.md)           | Diagrama y descripción de la arquitectura del cluster                   |
| [setup-guide.md](./setup-guide.md)             | Guía paso a paso para construir y levantar el cluster                   |
| [usage-guide.md](./usage-guide.md)             | Comandos HDFS y ejecución de jobs MapReduce                             |
| [troubleshooting.md](./troubleshooting.md)     | Problemas comunes y cómo resolverlos                                    |

## Quick Start

```bash
# Desde el directorio raíz del proyecto
cd /Users/starla-io/projects/hadoop

# 1. Construir imágenes
docker compose build

# 2. Levantar el cluster
docker compose up -d

# 3. Verificar que todos los nodos están corriendo
docker compose ps

# 4. Verificar DataNodes registrados (debe mostrar 2)
docker exec namenode hdfs dfsadmin -report
```

**Web UIs:**

- NameNode: http://localhost:9870
- ResourceManager: http://localhost:8088
- JobHistory: http://localhost:19888
