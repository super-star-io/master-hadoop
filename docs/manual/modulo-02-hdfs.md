# Módulo 2: HDFS a Fondo

> **Tiempo estimado:** ~3 horas  
> **Nivel:** Básico-Intermedio  
> **Prerequisito:** Módulo 1 completado

---

## 2.1 Arquitectura Interna de HDFS

### Cómo HDFS escribe un archivo

```
CLIENTE
  │
  │ 1. "Quiero escribir datos.csv (500 MB)"
  ▼
NAMENODE ←━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━┓
  │                                          ┃ 8. Confirma escritura
  │ 2. "Divide en 4 bloques de 128 MB"      ┃
  │    "Escríbelos en: DataNode1, DataNode2" ┃
  ▼                                          ┃
CLIENTE                                      ┃
  │                                          ┃
  │ 3. Conecta al DataNode1 para bloque 1   ┃
  ▼                                          ┃
DATANODE1 ──────────────────────────────→ DATANODE2
  │        4. Replica bloque 1              │
  │ 5. ACK a cliente                        │
  │                                         │
  (repite para bloques 2, 3, 4)             │
```

### Flujo de lectura

```
CLIENTE → NAMENODE: "¿Dónde está datos.csv?"
NAMENODE → CLIENTE: "Bloque1 en DN1|DN2, Bloque2 en DN1|DN2..."
CLIENTE → DATANODE más cercano: Lee cada bloque directamente
```

El NameNode **no transfiere datos**, solo metadatos. Por eso escala bien.

---

## 2.2 Estructura de Directorios en HDFS

HDFS tiene una jerarquía similar a un sistema Unix:

```bash
docker exec -it namenode bash
```

```bash
# Ver el directorio raíz
hdfs dfs -ls /

# Crear una estructura de proyecto
hdfs dfs -mkdir -p /proyecto/raw
hdfs dfs -mkdir -p /proyecto/procesado
hdfs dfs -mkdir -p /proyecto/output
hdfs dfs -mkdir -p /logs
hdfs dfs -mkdir -p /tmp

# Ver la estructura
hdfs dfs -ls -R /proyecto
```

### Convenciones de directorios en producción

```
/user/<username>/      ← directorio home de cada usuario
/data/raw/             ← datos crudos de entrada
/data/processed/       ← datos limpios/transformados
/app/logs/             ← logs de aplicaciones
/tmp/                  ← archivos temporales
```

---

## 2.3 Comandos HDFS esenciales — Nivel 1

### Operaciones básicas de archivos

```bash
# ── SUBIR ARCHIVOS ──────────────────────────────────────────────
# Método 1: un archivo
hdfs dfs -put /ruta/local/archivo.txt /hdfs/destino/

# Método 2: desde stdin (muy útil para datos generados on-the-fly)
echo "dato1,dato2,dato3" | hdfs dfs -put - /datos/archivo.csv

# Método 3: copiar si no existe (no sobreescribe)
hdfs dfs -copyFromLocal -f /local/archivo.txt /hdfs/

# ── DESCARGAR ARCHIVOS ──────────────────────────────────────────
# Al sistema de archivos local
hdfs dfs -get /hdfs/archivo.txt /tmp/local_copy.txt

# Ver contenido sin descargar
hdfs dfs -cat /hdfs/archivo.txt
hdfs dfs -tail /hdfs/archivo.txt          # las últimas líneas
hdfs dfs -text /hdfs/archivo.txt          # auto-detecta compresión

# ── INFORMACIÓN ─────────────────────────────────────────────────
hdfs dfs -ls /ruta/                       # listar directorio
hdfs dfs -ls -R /ruta/                    # recursivo
hdfs dfs -du -h /ruta/                    # tamaño de cada archivo
hdfs dfs -du -h -s /ruta/                 # tamaño total
hdfs dfs -df -h /                         # espacio libre del cluster
hdfs dfs -count /ruta/                    # dirs, files, bytes

# ── MOVER/COPIAR/BORRAR ─────────────────────────────────────────
hdfs dfs -cp /origen/ /destino/           # copiar
hdfs dfs -mv /origen/ /destino/           # mover (renombrar)
hdfs dfs -rm /archivo.txt                 # borrar archivo
hdfs dfs -rm -r /directorio/             # borrar carpeta recursiva
hdfs dfs -rm -skipTrash /archivo.txt      # borrar sin papelera
```

### Práctica: Crea una estructura de datos de ventas

```bash
# Genera datos de ventas de ejemplo
docker exec -it namenode bash -c "
# Crear datos CSV simulando registros de ventas
cat <<'EOF' > /tmp/ventas_enero.csv
fecha,producto,cantidad,precio,ciudad
2026-01-01,laptop,2,15000,CDMX
2026-01-01,mouse,5,350,Guadalajara
2026-01-02,laptop,1,15000,Monterrey
2026-01-02,teclado,3,800,CDMX
2026-01-03,monitor,2,8500,Guadalajara
2026-01-03,mouse,10,350,Monterrey
2026-01-03,laptop,3,15000,CDMX
EOF

cat <<'EOF' > /tmp/ventas_febrero.csv
fecha,producto,cantidad,precio,ciudad
2026-02-01,laptop,4,15000,CDMX
2026-02-01,mouse,8,350,Guadalajara
2026-02-02,teclado,6,800,Monterrey
2026-02-02,monitor,3,8500,CDMX
2026-02-03,laptop,2,15000,Guadalajara
EOF

# Subir a HDFS
hdfs dfs -mkdir -p /ventas/raw/2026/enero
hdfs dfs -mkdir -p /ventas/raw/2026/febrero
hdfs dfs -put /tmp/ventas_enero.csv /ventas/raw/2026/enero/
hdfs dfs -put /tmp/ventas_febrero.csv /ventas/raw/2026/febrero/

# Verificar
echo '=== Estructura en HDFS ==='
hdfs dfs -ls -R /ventas/
echo '=== Tamaño total ==='
hdfs dfs -du -h -s /ventas/
echo '=== Contenido enero ==='
hdfs dfs -cat /ventas/raw/2026/enero/ventas_enero.csv
"
```

---

## 2.4 Comandos HDFS — Nivel 2: Metadatos y Bloques

```bash
# ── ESTADÍSTICAS DE ARCHIVOS ────────────────────────────────────
# Ver stat de un archivo (%b=bytes, %r=replicación, %n=nombre, %o=block size)
docker exec namenode hdfs dfs -stat "%n - %b bytes - repl:%r - bloque:%o" /ventas/raw/2026/enero/ventas_enero.csv

# ── VERIFICAR INTEGRIDAD ────────────────────────────────────────
# fsck = filesystem check (muestra bloques y ubicaciones)
docker exec namenode hdfs fsck /ventas/ -files -blocks -locations 2>&1 | grep -v "^$" | head -40

# ── CAMBIAR REPLICACIÓN ─────────────────────────────────────────
# Cambiar factor de replicación de un archivo específico a 1
docker exec namenode hdfs dfs -setrep -w 1 /ventas/raw/2026/enero/ventas_enero.csv
# Verificar que cambió
docker exec namenode hdfs dfs -stat "%r" /ventas/raw/2026/enero/ventas_enero.csv

# Volver a replicación 2
docker exec namenode hdfs dfs -setrep -w 2 /ventas/raw/2026/enero/ventas_enero.csv

# ── PERMISOS (como Unix) ────────────────────────────────────────
docker exec namenode hdfs dfs -chmod 755 /ventas/
docker exec namenode hdfs dfs -chown root:supergroup /ventas/
docker exec namenode hdfs dfs -ls /ventas/    # ver permisos
```

---

## 2.5 Formatos de Almacenamiento en HDFS

Uno de los temas más importantes para el rendimiento en producción:

### Texto plano (CSV, TSV, JSON)

```bash
# Lo que ya usamos — simple pero ineficiente
# Sin compresión, sin columnar, no splittable si está comprimido con gzip
```

### Compresión con Snappy / Gzip

```bash
# Comprimir un archivo antes de subirlo a HDFS
docker exec -it namenode bash -c "
    gzip -c /tmp/ventas_enero.csv > /tmp/ventas_enero.csv.gz
    hdfs dfs -put /tmp/ventas_enero.csv.gz /ventas/raw/2026/enero/
    echo '=== Comparación de tamaños ==='
    hdfs dfs -du -h /ventas/raw/2026/enero/
"
```

> **💡 Importante**: GZip **no es splittable** — Hadoop no puede dividir un .gz en múltiples bloques. Usa **Snappy** o **Bzip2** para archivos grandes que necesiten procesamiento paralelo.

### Formato Sequence File (nativo de Hadoop)

```bash
# SequenceFile: formato binario de Hadoop con key-value pairs
# Splittable, soporta compresión por bloque
# Se usa en pipelines internos de MapReduce
```

### El estándar moderno: Parquet y ORC

```bash
# Parquet y ORC son formatos columnar — ideales con Hive, Spark, Presto
# Con Hadoop puro los usarías vía Hive o Spark
# En este curso usaremos texto plano y SequenceFiles para aprender los fundamentos
```

---

## 2.6 SafeMode: Qué es y Cómo Manejarlo

```bash
# SafeMode = modo lectura del NameNode durante el arranque
# HDFS entra en SafeMode al iniciar para verificar que los bloques
# están correctamente replicados antes de aceptar escrituras

# Ver el estado actual
docker exec namenode hdfs dfsadmin -safemode get

# En un cluster productivo, el NameNode sale de SafeMode automáticamente
# cuando el % de bloques replicados supera el umbral (99.9% por defecto)

# Forzar salida de SafeMode (útil en desarrollo)
docker exec namenode hdfs dfsadmin -safemode leave

# Entrar a SafeMode manualmente (para mantenimiento)
docker exec namenode hdfs dfsadmin -safemode enter
# ... hacer mantenimiento ...
docker exec namenode hdfs dfsadmin -safemode leave
```

---

## 2.7 Snapshots: Puntos de Restauración

```bash
docker exec -it namenode bash -c "
# 1. Habilitar snapshots en un directorio
hdfs dfsadmin -allowSnapshot /ventas

# 2. Crear un snapshot
hdfs dfs -createSnapshot /ventas backup_20260220

# 3. Listar snapshots
hdfs lsSnapshottableDir

# 4. Ver diferencias desde el snapshot
echo 'nuevo dato' | hdfs dfs -put - /ventas/raw/nuevo_archivo.txt
hdfs snapshotDiff /ventas/ backup_20260220 .

# 5. Restaurar un archivo desde snapshot
hdfs dfs -cp /ventas/.snapshot/backup_20260220/raw /ventas/raw_restaurado

# 6. Borrar snapshot
hdfs dfs -deleteSnapshot /ventas backup_20260220
"
```

---

## 2.8 Práctica Completa: Simulación de Pipeline de Datos

Simula un flujo real de datos: ingesta → validación → almacenamiento:

```bash
docker exec -it namenode bash -c "
echo '=== SIMULACIÓN DE PIPELINE DE DATOS ==='

# PASO 1: Ingesta — Simular datos llegando de múltiples fuentes
for dia in 01 02 03 04 05; do
    cat > /tmp/log_\${dia}.txt <<EOF
2026-02-\${dia} 10:00:01 ERROR: Timeout en conexión a DB
2026-02-\${dia} 10:00:05 INFO: Request procesado en 230ms
2026-02-\${dia} 10:00:07 INFO: Request procesado en 145ms
2026-02-\${dia} 10:00:09 WARN: Memoria al 80%
2026-02-\${dia} 10:00:12 INFO: Request procesado en 310ms
EOF
    hdfs dfs -put /tmp/log_\${dia}.txt /logs/raw/2026/02/
    echo \"  ✓ Subido log_\${dia}.txt\"
done

# PASO 2: Verificar ingesta
echo ''
echo '=== Archivos en HDFS ==='
hdfs dfs -ls -R /logs/raw/2026/02/

# PASO 3: Estadísticas de almacenamiento
echo ''
echo '=== Estadísticas del directorio ==='
hdfs dfs -count -q /logs/raw/
echo 'Formato: QUOTA REMAINING_QUOTA SPACE_QUOTA REMAINING_SPACE_QUOTA DIR_COUNT FILE_COUNT CONTENT_SIZE PATH'

# PASO 4: Integridad del filesystem
echo ''
echo '=== Verificación de integridad ==='
hdfs fsck /logs/raw/2026/02/ 2>&1 | tail -5
"
```

---

## Resumen del Módulo 2

| Habilidad             | Comando principal                    |
| --------------------- | ------------------------------------ |
| Subir datos           | `hdfs dfs -put` / `hdfs dfs -put -`  |
| Ver/leer datos        | `hdfs dfs -ls`, `-cat`, `-tail`      |
| Ver tamaños           | `hdfs dfs -du -h`, `-df -h`          |
| Verificar bloques     | `hdfs fsck /ruta -files -blocks`     |
| Gestionar replicación | `hdfs dfs -setrep -w N /ruta/`       |
| SafeMode              | `hdfs dfsadmin -safemode get/leave`  |
| Snapshots             | `-createSnapshot`, `-deleteSnapshot` |

**→ Siguiente módulo:** [Módulo 3: MapReduce y YARN](./modulo-03-mapreduce-yarn.md)
