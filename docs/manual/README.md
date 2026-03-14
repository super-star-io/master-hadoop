# 📚 Manual Hadoop: De Principiante a Experto

Guía de aprendizaje progresivo usando el cluster Hadoop 3.3.6 ya activo en Docker.

---

## Ruta de Aprendizaje

```
Módulo 1 → Módulo 2 → Módulo 3 → Módulo 4 → Módulo 5
[Fundamentos] [HDFS] [MapReduce] [Administración] [Casos Avanzados]
~2 horas     ~3 horas  ~4 horas    ~3 horas         ~5 horas
```

## Módulos

| #   | Módulo                                            | Tema                                                     | Tiempo Estimado |
| --- | ------------------------------------------------- | -------------------------------------------------------- | --------------- |
| 1   | [Fundamentos](./modulo-01-fundamentos.md)         | ¿Qué es Hadoop?, arquitectura, ecosistema                | ~2 h            |
| 2   | [HDFS a Fondo](./modulo-02-hdfs.md)               | Sistema de archivos distribuido, operaciones, diseño     | ~3 h            |
| 3   | [MapReduce y YARN](./modulo-03-mapreduce-yarn.md) | Procesamiento distribuido, jobs, ejemplos en Python/Java | ~4 h            |
| 4   | [Administración](./modulo-04-administracion.md)   | Monitoreo, tuning, safemode, balanceo, logs              | ~3 h            |
| 5   | [Casos Avanzados](./modulo-05-casos-avanzados.md) | Hadoop Streaming, particionado, joins, benchmarks        | ~5 h            |

---

## Antes de Empezar

Verifica que el cluster esté corriendo:

```bash
cd /Users/starla-io/projects/hadoop
docker compose ps
```

Debes ver todos los servicios en `Up (healthy)` o `Up`. Si no, consulta:

- [Setup Guide](../setup-guide.md)
- [Troubleshooting](../troubleshooting.md)

## Acceso al Cluster

```bash
# Entrar al NameNode (desde aquí ejecutamos todos los comandos Hadoop)
docker exec -it namenode bash
```

## Web UIs para Reforzar el Aprendizaje

Abre estas URLs mientras practicas — verás los efectos de tus comandos en tiempo real:

| Interfaz            | URL                    | Qué ver aquí                                 |
| ------------------- | ---------------------- | -------------------------------------------- |
| **NameNode**        | http://localhost:9870  | Sistema de archivos HDFS, DataNodes, bloques |
| **ResourceManager** | http://localhost:8088  | Jobs YARN, recursos del cluster              |
| **DataNode 1**      | http://localhost:9864  | Actividad del DataNode 1                     |
| **DataNode 2**      | http://localhost:9865  | Actividad del DataNode 2                     |
| **JobHistory**      | http://localhost:19888 | Historial de jobs MapReduce                  |

---

> **💡 Consejo**: Abre cada módulo con la Web UI del NameNode en http://localhost:9870 en paralelo — podrás ver visualmente cómo tus comandos afectan al sistema.
