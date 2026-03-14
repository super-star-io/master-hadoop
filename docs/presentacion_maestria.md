---
marp: true
theme: default
paginate: true
header: "Maestría en Inteligencia Artificial - Big Data"
footer: "Ecosistema Hadoop + Hive @ starla-io"
backgroundColor: #fff
style: |
  section {
    font-family: 'Inter', sans-serif;
  }
  h1 {
    color: #1a73e8;
  }
  h2 {
    color: #5f6368;
  }
---

# Ingestión y Análisis de Datos No Estructurados

## Ecosistema Hadoop, Hive & Hue

**Presentación de Proyecto Final**

---

# 🎯 Objetivo del Proyecto

Transformar datos **no estructurados** (Documentos PDF) en información **estructurada y consultable** mediante un cluster distribuido.

- **Arquitectura**: 7 contenedores Docker.
- **Pipeline**: Extracción automatizada con Python.
- **Analítica**: SQL masivo sobre HDFS.

---

# 🏛️ Arquitectura del Cluster (Hadoop 3.3.6)

- **HDFS**: Capa de Almacenamiento Distribuido.
  - NameNode (Master) + 2 DataNodes (Workers).
  - Factor de Replicación = 2.
- **YARN**: Gestión de Recursos.
  - ResourceManager + 2 NodeManagers.
- **Hive**: Data Warehouse Distribuido.
  - HiveServer2 + Metastore (PostgreSQL).
- **Hue**: Interfaz Web para democratización de datos.

---

# 📄 El Desafío del PDF

- El PDF es un formato orientado a la visualización, no al procesamiento.
- **Reto**: Extraer texto manteniendo la relación con la página y el documento origen.
- **Solución**: Script de ETL personalizado en Python (`pdf_ingest.py`).

---

# 🔄 El Pipeline de Datos

1. **Extraction (Local)**: `pdfminer.six` parsea el contenido.
2. **Transformation**: Normalización a CSV (Título | Página | Texto).
3. **Internal Load**: Copia de CSV local al NameNode.
4. **HDFS Upload**: Inyección en el sistema de archivos distribuido.
5. **Hive Exposure**: Tabla externa sobre los archivos CSV.

---

# 🐝 Análisis en Hive (SQL sobre HDFS)

```sql
-- Buscar términos clave en toda la biblioteca
SELECT titulo, pagina, texto
FROM libros.contenido
WHERE LOWER(texto) LIKE '%machine learning%'
ORDER BY titulo, pagina;

-- Estadísticas de densidad de información
SELECT titulo, AVG(LENGTH(texto)) AS avg_chars
FROM libros.contenido
GROUP BY titulo
ORDER BY avg_chars DESC;
```

---

# 🛠️ Casos de Uso Reales

- **Investigación**: Búsqueda inmediata de conceptos en cientos de libros.
- **Legal**: Auditoría de términos en contratos digitalizados.
- **Educación**: Generación de índices automáticos de contenidos.

---

# 🚦 Troubleshooting & Lecciones Aprendidas

- **Thrift Protocols**: El cambio de protocolo binario a HTTP para estabilidad en la nube/Docker.
- **Autenticación**: Manejo de headers Basic Auth y errores de parsing en Java (Empty Passwords).
- **Persistencia**: La importancia de los volúmenes de Docker para evitar pérdida de metadatos.

---

# ✅ Conclusiones

- El ecosistema Hadoop/Hive sigue siendo el estándar para ETLs complejos.
- La democratización del dato se logra mediante herramientas como **Hue**.
- El desacoplamiento entre almacenamiento (HDFS) y esquema (Hive) permite una flexibilidad total.

---

# ❓ Preguntas

**¡Gracias por su atención!**
_Código y Documentación disponibles en el repositorio local._
