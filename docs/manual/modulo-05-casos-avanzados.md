# Módulo 5: Casos Avanzados

> **Tiempo estimado:** ~5 horas  
> **Nivel:** Avanzado  
> **Prerequisito:** Módulos 1-4 completados

---

## 5.1 Job Chaining: Pipelines con Múltiples Jobs

En producción rara vez tienes un solo job. Los **pipelines** encadenan múltiples jobs donde el output de uno es el input del siguiente.

### Patrón: ETL (Extract → Transform → Load)

```bash
docker exec -it namenode bash -c "
echo '=== PIPELINE ETL DE 3 ETAPAS ==='

# ── ETAPA 1: EXTRACCIÓN ─────────────────────────────────────────
echo ''
echo '--- Etapa 1: Preparar datos crudos ---'
cat <<'EOF' > /tmp/transacciones.csv
id,usuario,monto,tipo,fecha,status
1,user001,1500.00,compra,2026-01-15,OK
2,user002,-200.00,devolucion,2026-01-15,OK
3,user003,0.00,error,2026-01-16,ERR
4,user001,3200.50,compra,2026-01-16,OK
5,user004,850.00,compra,2026-01-17,OK
6,user002,1100.00,compra,2026-01-17,OK
7,user003,99.99,compra,2026-01-18,OK
8,user001,450.25,compra,2026-01-18,OK
EOF
hdfs dfs -mkdir -p /etl/raw
hdfs dfs -put -f /tmp/transacciones.csv /etl/raw/
echo 'Datos crudos en /etl/raw/'

# ── MAPPER ETAPA 2: FILTRAR + TRANSFORMAR ───────────────────────
cat <<'PYEOF' > /tmp/mapper_filter.py
#!/usr/bin/env python3
import sys

for line in sys.stdin:
    line = line.strip()
    if line.startswith('id'):  # skip header
        continue
    parts = line.split(',')
    if len(parts) != 6:
        continue
    id_, usuario, monto, tipo, fecha, status = parts
    # Filtrar: solo transacciones OK con monto > 0
    try:
        monto_f = float(monto)
        if status == 'OK' and monto_f > 0:
            print(f'{usuario}\t{monto_f:.2f}')
    except ValueError:
        pass
PYEOF

# ── REDUCER ETAPA 2: AGREGAR POR USUARIO ────────────────────────
cat <<'PYEOF' > /tmp/reducer_agg.py
#!/usr/bin/env python3
import sys

usuario_actual = None
total = 0.0
num_txn = 0

for line in sys.stdin:
    line = line.strip()
    parts = line.split('\t')
    if len(parts) != 2:
        continue
    usuario, monto = parts
    monto = float(monto)

    if usuario == usuario_actual:
        total += monto
        num_txn += 1
    else:
        if usuario_actual:
            promedio = total / num_txn
            print(f'{usuario_actual}\t{total:.2f}\t{num_txn}\t{promedio:.2f}')
        usuario_actual = usuario
        total = monto
        num_txn = 1

if usuario_actual:
    promedio = total / num_txn
    print(f'{usuario_actual}\t{total:.2f}\t{num_txn}\t{promedio:.2f}')
PYEOF

chmod +x /tmp/mapper_filter.py /tmp/reducer_agg.py

# ── EJECUTAR ETAPA 2 ─────────────────────────────────────────────
echo ''
echo '--- Etapa 2: Filtrar y agregar ---'
hdfs dfs -rm -r /etl/stage2 2>/dev/null || true
yarn jar \$HADOOP_HOME/share/hadoop/tools/lib/hadoop-streaming-*.jar \
    -files /tmp/mapper_filter.py,/tmp/reducer_agg.py \
    -mapper mapper_filter.py \
    -reducer reducer_agg.py \
    -input /etl/raw \
    -output /etl/stage2 \
    -jobconf mapreduce.job.reduces=1 2>/dev/null
echo 'Stage 2 completado'
hdfs dfs -cat /etl/stage2/part-00000
echo 'Formato: usuario\ttotal_gastado\tnum_transacciones\tpromedio'

# ── MAPPER ETAPA 3: CLASIFICAR USUARIOS ─────────────────────────
cat <<'PYEOF' > /tmp/mapper_classify.py
#!/usr/bin/env python3
import sys

for line in sys.stdin:
    line = line.strip()
    parts = line.split('\t')
    if len(parts) != 4:
        continue
    usuario, total, num_txn, promedio = parts
    total = float(total)
    # Clasificar por volumen de compra
    if total > 3000:
        segmento = 'VIP'
    elif total > 1000:
        segmento = 'Frecuente'
    else:
        segmento = 'Ocasional'
    print(f'{segmento}\t{usuario}\t{total:.2f}')
PYEOF

cat <<'PYEOF' > /tmp/reducer_report.py
#!/usr/bin/env python3
import sys

segmento_actual = None
usuarios = []
total_segmento = 0

for line in sys.stdin:
    line = line.strip()
    parts = line.split('\t')
    if len(parts) != 3:
        continue
    segmento, usuario, total = parts
    total = float(total)

    if segmento == segmento_actual:
        usuarios.append(usuario)
        total_segmento += total
    else:
        if segmento_actual:
            print(f'{segmento_actual}\t{len(usuarios)} usuarios\t${total_segmento:,.2f} total')
        segmento_actual = segmento
        usuarios = [usuario]
        total_segmento = total

if segmento_actual:
    print(f'{segmento_actual}\t{len(usuarios)} usuarios\t${total_segmento:,.2f} total')
PYEOF
chmod +x /tmp/mapper_classify.py /tmp/reducer_report.py

# ── EJECUTAR ETAPA 3 ─────────────────────────────────────────────
echo ''
echo '--- Etapa 3: Reporte de segmentación ---'
hdfs dfs -rm -r /etl/output 2>/dev/null || true
yarn jar \$HADOOP_HOME/share/hadoop/tools/lib/hadoop-streaming-*.jar \
    -files /tmp/mapper_classify.py,/tmp/reducer_report.py \
    -mapper mapper_classify.py \
    -reducer reducer_report.py \
    -input /etl/stage2 \
    -output /etl/output \
    -jobconf mapreduce.job.reduces=1 2>/dev/null
echo ''
echo '=== REPORTE FINAL DE SEGMENTACIÓN ==='
echo 'Segmento | Clientes | Volumen'
hdfs dfs -cat /etl/output/part-00000
"
```

---

## 5.2 Particionado Personalizado

El **Partitioner** decide qué Reducer recibe cada clave. Con el particionado por defecto (HashPartitioner), los datos se distribuyen uniformemente pero sin control semántico.

```bash
docker exec -it namenode bash -c "
# Mapper que incluye región en la clave para routing explícito
cat <<'PYEOF' > /tmp/mapper_region.py
#!/usr/bin/env python3
import sys

for line in sys.stdin:
    line = line.strip()
    if line.startswith('fecha'):
        continue
    parts = line.split(',')
    if len(parts) == 5:
        fecha, producto, cantidad, precio, ciudad = parts
        # Asignar región según ciudad
        if ciudad in ['CDMX', 'Guadalajara']:
            region = 'CENTRO'
        else:
            region = 'NORTE'
        # Clave: region|producto para que vayan al mismo reducer
        try:
            ingreso = int(cantidad) * int(precio)
            print(f'{region}|{producto}\t{ingreso}')
        except ValueError:
            pass
PYEOF

cat <<'PYEOF' > /tmp/reducer_region.py
#!/usr/bin/env python3
import sys

clave_actual = None
total = 0

for line in sys.stdin:
    line = line.strip()
    parts = line.split('\t')
    if len(parts) != 2:
        continue
    clave, ingreso = parts
    ingreso = int(ingreso)
    if clave == clave_actual:
        total += ingreso
    else:
        if clave_actual:
            region, producto = clave_actual.split('|')
            print(f'{region}\t{producto}\t\${total:,}')
        clave_actual = clave
        total = ingreso

if clave_actual:
    region, producto = clave_actual.split('|')
    print(f'{region}\t{producto}\t\${total:,}')
PYEOF
chmod +x /tmp/mapper_region.py /tmp/reducer_region.py

hdfs dfs -rm -r /ventas/por_region 2>/dev/null || true

yarn jar \$HADOOP_HOME/share/hadoop/tools/lib/hadoop-streaming-*.jar \
    -files /tmp/mapper_region.py,/tmp/reducer_region.py \
    -mapper mapper_region.py \
    -reducer reducer_region.py \
    -input /ventas/raw/ \
    -output /ventas/por_region \
    -jobconf mapreduce.job.reduces=2 2>/dev/null

echo '=== Ventas por Región y Producto ==='
hdfs dfs -cat /ventas/por_region/part-00000 2>/dev/null
hdfs dfs -cat /ventas/por_region/part-00001 2>/dev/null
"
```

---

## 5.3 Join de Datasets en MapReduce

Uno de los patrones de diseño más comunes: Reduce-Side Join.

```bash
docker exec -it namenode bash -c "
# Dataset 1: Catálogo de productos
cat <<'EOF' > /tmp/productos.csv
producto_id,nombre,categoria,costo
P001,laptop,electronica,12000
P002,mouse,electronica,200
P003,teclado,electronica,500
P004,monitor,electronica,6000
EOF

# Dataset 2: Transacciones
cat <<'EOF' > /tmp/orders.csv
order_id,producto_id,cantidad,fecha
O001,P001,2,2026-01-15
O002,P002,5,2026-01-16
O003,P001,1,2026-01-17
O004,P003,3,2026-01-17
O005,P004,2,2026-01-18
EOF

hdfs dfs -mkdir -p /join/productos /join/orders
hdfs dfs -put -f /tmp/productos.csv /join/productos/
hdfs dfs -put -f /tmp/orders.csv /join/orders/

# ── MAPPER JOIN: Añade etiqueta de fuente ─────────────────────────
cat <<'PYEOF' > /tmp/mapper_join.py
#!/usr/bin/env python3
import sys
import os

# Detectar el archivo de origen por su nombre
filename = os.environ.get('mapreduce_map_input_file', '')

for line in sys.stdin:
    line = line.strip()
    if not line or line.startswith('producto_id') or line.startswith('order_id'):
        continue
    parts = line.split(',')
    if 'productos' in filename and len(parts) == 4:
        prod_id, nombre, categoria, costo = parts
        # tag P = producto
        print(f'{prod_id}\tP\t{nombre}\t{categoria}\t{costo}')
    elif 'orders' in filename and len(parts) == 4:
        order_id, prod_id, cantidad, fecha = parts
        # tag O = order
        print(f'{prod_id}\tO\t{order_id}\t{cantidad}\t{fecha}')
PYEOF

# ── REDUCER JOIN: Agrupa por producto_id y hace el join ─────────
cat <<'PYEOF' > /tmp/reducer_join.py
#!/usr/bin/env python3
import sys

clave_actual = None
producto_info = None
orders = []

def emit_join(prod_id, prod_info, orders_list):
    if prod_info and orders_list:
        nombre, categoria, costo = prod_info
        for order in orders_list:
            order_id, cantidad, fecha = order
            ingreso = int(cantidad) * int(costo)
            print(f'{order_id}\t{prod_id}\t{nombre}\t{categoria}\t{cantidad}\t${ingreso:,}\t{fecha}')

for line in sys.stdin:
    line = line.strip()
    parts = line.split('\t')
    if len(parts) < 4:
        continue

    prod_id = parts[0]
    tag = parts[1]

    if prod_id != clave_actual:
        if clave_actual:
            emit_join(clave_actual, producto_info, orders)
        clave_actual = prod_id
        producto_info = None
        orders = []

    if tag == 'P':
        producto_info = (parts[2], parts[3], parts[4])
    elif tag == 'O':
        orders.append((parts[2], parts[3], parts[4]))

if clave_actual:
    emit_join(clave_actual, producto_info, orders)
PYEOF
chmod +x /tmp/mapper_join.py /tmp/reducer_join.py

hdfs dfs -rm -r /join/output 2>/dev/null || true

yarn jar \$HADOOP_HOME/share/hadoop/tools/lib/hadoop-streaming-*.jar \
    -files /tmp/mapper_join.py,/tmp/reducer_join.py \
    -mapper mapper_join.py \
    -reducer reducer_join.py \
    -input /join/productos,/join/orders \
    -output /join/output \
    -jobconf mapreduce.job.reduces=1 2>/dev/null

echo '=== RESULTADO DEL JOIN ==='
echo 'OrderID  ProdID  Nombre   Categoría  Cantidad  Ingreso   Fecha'
hdfs dfs -cat /join/output/part-00000
"
```

---

## 5.4 Benchmark: TeraSort

Los benchmarks industriales de Hadoop miden el tiempo en **ordenar 1 TB de datos**. TeraSort es el estándar:

```bash
# Nota: con tu cluster de Docker con 2 DataNodes, usa un dataset más pequeño

docker exec -it namenode bash -c "
echo '=== BENCHMARK TERASORT ==='
echo 'Generando 100,000 registros (10 MB de datos) ...'
hdfs dfs -rm -r /benchmark/ 2>/dev/null || true

# Fase 1: Generar datos (TeraGen)
START=\$(date +%s)
yarn jar \$HADOOP_HOME/share/hadoop/mapreduce/hadoop-mapreduce-examples-*.jar \
    teragen 100000 /benchmark/input 2>/dev/null
END=\$(date +%s)
echo \"TeraGen completado en \$((END-START)) segundos\"

# Fase 2: Ordenar (TeraSort)
START=\$(date +%s)
yarn jar \$HADOOP_HOME/share/hadoop/mapreduce/hadoop-mapreduce-examples-*.jar \
    terasort /benchmark/input /benchmark/sorted 2>/dev/null
END=\$(date +%s)
echo \"TeraSort completado en \$((END-START)) segundos\"

# Fase 3: Validar (TeraValidate)
yarn jar \$HADOOP_HOME/share/hadoop/mapreduce/hadoop-mapreduce-examples-*.jar \
    teravalidate /benchmark/sorted /benchmark/report 2>/dev/null

echo ''
echo '=== RESULTADO DE VALIDACIÓN ==='
hdfs dfs -cat /benchmark/report/part-r-00000
echo ''
echo '=== TAMAÑO DE LOS DATOS PROCESADOS ==='
hdfs dfs -du -h /benchmark/
"
```

---

## 5.5 Patrones de Diseño MapReduce

### Patrón 1: Top-N

```bash
docker exec -it namenode bash -c "
# Obtener las 3 ciudades con mayor venta total
cat <<'PYEOF' > /tmp/mapper_topn.py
#!/usr/bin/env python3
import sys

for line in sys.stdin:
    line = line.strip()
    if line.startswith('fecha') or not line:
        continue
    parts = line.split(',')
    if len(parts) == 5:
        fecha, producto, cantidad, precio, ciudad = parts
        try:
            ingreso = int(cantidad) * int(precio)
            # Clave fija 'ALL' para que vayan al mismo reducer
            print(f'ALL\t{ciudad}\t{ingreso}')
        except ValueError:
            pass
PYEOF

cat <<'PYEOF' > /tmp/reducer_topn.py
#!/usr/bin/env python3
import sys
from collections import defaultdict

# TOP-N (N=3)
N = 3
ventas_ciudad = defaultdict(int)

for line in sys.stdin:
    line = line.strip()
    parts = line.split('\t')
    if len(parts) == 3:
        _, ciudad, ingreso = parts
        ventas_ciudad[ciudad] += int(ingreso)

# Ordenar y emitir top N
top_n = sorted(ventas_ciudad.items(), key=lambda x: x[1], reverse=True)[:N]
for rank, (ciudad, total) in enumerate(top_n, 1):
    print(f'#{rank}\t{ciudad}\t\${total:,}')
PYEOF
chmod +x /tmp/mapper_topn.py /tmp/reducer_topn.py

hdfs dfs -rm -r /ventas/topn 2>/dev/null || true
yarn jar \$HADOOP_HOME/share/hadoop/tools/lib/hadoop-streaming-*.jar \
    -files /tmp/mapper_topn.py,/tmp/reducer_topn.py \
    -mapper mapper_topn.py \
    -reducer reducer_topn.py \
    -input /ventas/raw/ \
    -output /ventas/topn \
    -jobconf mapreduce.job.reduces=1 2>/dev/null

echo '=== TOP 3 CIUDADES POR VENTAS ==='
hdfs dfs -cat /ventas/topn/part-00000
"
```

### Patrón 2: Grep distribuido

```bash
docker exec -it namenode bash -c "
# Buscar todas las líneas de log que contienen ERROR
yarn jar \$HADOOP_HOME/share/hadoop/mapreduce/hadoop-mapreduce-examples-*.jar \
    grep \
    /logs/raw/ \
    /logs/errores \
    'ERROR' 2>/dev/null

echo '=== Líneas de ERROR encontradas ==='
hdfs dfs -cat /logs/errores/part-r-00000 2>/dev/null | head -20
"
```

---

## 5.6 Preparación para el Ecosistema: ¿Qué sigue?

Ahora que dominas Hadoop, estos son los siguientes pasos naturales:

### Apache Hive — SQL sobre Hadoop

```
Hive traduce SQL → Jobs MapReduce automáticamente
HQL: SELECT ciudad, SUM(precio*cantidad) FROM ventas GROUP BY ciudad
```

Para instarlo en tu cluster: agregar `hive:latest` a `docker-compose.yml`.

### Apache Spark — Procesamiento en Memoria

Spark es 100x más rápido que MapReduce para iteraciones (ML, grafos).  
Usa el mismo HDFS y YARN — compatible con tu cluster actual.

```python
# PySpark sobre tu cluster Hadoop
from pyspark.sql import SparkSession
spark = SparkSession.builder.master("yarn").getOrCreate()
df = spark.read.csv("hdfs://namenode:8020/ventas/raw/")
df.groupBy("ciudad").sum("ingreso").show()
```

### Apache Sqoop — Migración RDBMS → HDFS

```bash
# Importar tabla MySQL a HDFS (una vez que tengas MySQL)
sqoop import \
  --connect jdbc:mysql://db-host/empresa_db \
  --table ventas \
  --target-dir /datos/ventas_mysql \
  --m 4
```

### Apache Flume — Ingesta de Logs en Streaming

Para ingestar logs en tiempo real desde servidores hacia HDFS.

---

## 5.7 Checklist: ¿Ya Eres un Experto?

Marca los que puedas hacer de memoria:

- [ ] Explicar el flujo Map → Shuffle → Reduce con un ejemplo
- [ ] Subir y leer archivos de HDFS con distintos comandos
- [ ] Ejecutar un job WordCount con Hadoop Streaming en Python
- [ ] Verificar la salud del cluster con `hdfs dfsadmin -report`
- [ ] Interpretar la Web UI del NameNode
- [ ] Diseñar un pipeline ETL de 3 etapas con job chaining
- [ ] Realizar un join de dos datasets en MapReduce
- [ ] Usar cuotas para controlar el espacio en HDFS
- [ ] Ejecutar un benchmark TeraSort
- [ ] Implementar el patrón Top-N con un reducer

Si tienes 9-10 ✅: **Eres un experto en Hadoop!** 🎉

---

## Resumen del Módulo 5 (y del Manual)

| Técnica                    | Aplicación                            |
| -------------------------- | ------------------------------------- |
| Job Chaining               | Pipelines ETL multi-etapa             |
| Particionado personalizado | Routing semántico de datos a reducers |
| Reduce-Side Join           | Combinar datasets por clave común     |
| TeraSort                   | Benchmark industrial de rendimiento   |
| Top-N Pattern              | Ranking de elementos más frecuentes   |
| Grep distribuido           | Búsqueda masiva en logs               |

### Recursos para continuar

- 📖 [Hadoop: The Definitive Guide](https://www.oreilly.com/library/view/hadoop-the-definitive/9781491901687/) — Tom White (O'Reilly)
- 🌐 [Apache Hadoop Documentation](https://hadoop.apache.org/docs/r3.3.6/)
- 🎓 [Cloudera Data Engineering](https://www.cloudera.com/training.html)
- 💻 [Hands-on Hadoop (Udemy)](https://www.udemy.com/course/the-ultimate-hands-on-hadoop-tame-your-big-data/)
