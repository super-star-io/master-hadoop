# Módulo 3: MapReduce y YARN

> **Tiempo estimado:** ~4 horas  
> **Nivel:** Intermedio  
> **Prerequisito:** Módulo 2 completado, datos en `/ventas/` y `/logs/`

---

## 3.1 El Paradigma MapReduce

MapReduce es un modelo de programación funcional inspirado en las funciones `map()` y `reduce()` de los lenguajes funcionales.

### Anatomía de un Job MapReduce

```
HDFS Input
[Bloque1] [Bloque2] [Bloque3] [Bloque4]
    │          │          │          │
    ▼          ▼          ▼          ▼
 Mapper1    Mapper2    Mapper3    Mapper4    ← Fase MAP (paralela)
 (k1,v1)   (k2,v2)   (k1,v3)   (k3,v4)
    │          │          │          │
    └──────────┴──────────┴──────────┘
              │ Partición + Ordenamiento
              ▼
         ─ SHUFFLE ─                         ← Automático
     k1→[v1,v3]  k2→[v2]  k3→[v4]
              │
    ┌─────────┼─────────┐
    ▼         ▼         ▼
 Reducer1  Reducer2  Reducer3               ← Fase REDUCE (paralela)
 (k1,sum)  (k2,sum)  (k3,sum)
    │         │         │
    └─────────┴─────────┘
              │
          HDFS Output
```

### Las 5 fases en detalle

1. **Input Split**: Hadoop divide el input en splits (un split → un Mapper)
2. **Map**: Transforma cada registro en pares `(clave, valor)`
3. **Combiner**: Mini-reducer local (opcional) — reduce tráfico de red
4. **Shuffle & Sort**: Agrupa todos los pares con la misma clave y los manda al mismo Reducer
5. **Reduce**: Agrega los valores por clave y escribe el resultado final

---

## 3.2 Jobs MapReduce incluidos en Hadoop

Hadoop trae varios ejemplos listos para usar:

```bash
# Ver todos los ejemplos disponibles
docker exec namenode bash -c "
    yarn jar \$HADOOP_HOME/share/hadoop/mapreduce/hadoop-mapreduce-examples-*.jar 2>&1 | head -30
"
```

Incluye: `wordcount`, `wordmean`, `pi`, `grep`, `sort`, `teragen`, `terasort`, `teravalidate`, `randomwriter`, entre otros.

---

## 3.3 Ejemplo 1: WordCount — El "Hola Mundo" de Hadoop

### Preparar los datos

```bash
docker exec -it namenode bash -c "
# Crear textos de ejemplo en español
cat <<'EOF' > /tmp/don_quijote.txt
En un lugar de la Mancha de cuyo nombre no quiero acordarme no ha mucho tiempo
que vivía un hidalgo de los de lanza en astillero adarga antigua rocín flaco y
galgo corredor una olla de algo más vaca que carnero salpicón las más noches
duelos y quebrantos los sábados lantejas los viernes algún palomino de añadidura
los domingos consumían las tres partes de su hacienda
EOF

cat <<'EOF' > /tmp/el_aleph.txt
La candente mañana de febrero en que Beatriz Viterbo murió después de una imperiosa
agonía que no se rebajó un solo momento ni al sentimentalismo ni al miedo cumplí
los carteles que mostraban bueyes blancos y que alguna vez habían iluminado la
infancia de Beatriz
EOF

# Subir al HDFS
hdfs dfs -mkdir -p /wordcount/input
hdfs dfs -put /tmp/don_quijote.txt /wordcount/input/
hdfs dfs -put /tmp/el_aleph.txt /wordcount/input/
echo '=== Archivos de entrada ==='
hdfs dfs -ls /wordcount/input/
"
```

### Ejecutar WordCount

```bash
docker exec -it namenode bash -c "
echo '=== Ejecutando WordCount ==='
yarn jar \$HADOOP_HOME/share/hadoop/mapreduce/hadoop-mapreduce-examples-*.jar \
    wordcount \
    /wordcount/input \
    /wordcount/output

echo ''
echo '=== Resultado (top 20 palabras más frecuentes) ==='
hdfs dfs -cat /wordcount/output/part-r-00000 | sort -k2 -rn | head -20
"
```

### Observar el job en la Web UI

Mientras corre (o en historial), visita http://localhost:8088:

- `Applications` → tu job con estado RUNNING → SUCCEEDED
- Haz clic en el job → verás los Mappers y Reducer en detalle

### Limpiar y repetir con más datos

```bash
docker exec namenode bash -c "
# Borrar output (necesario antes de re-ejecutar)
hdfs dfs -rm -r /wordcount/output
echo 'Output borrado. Listo para re-ejecutar.'
"
```

---

## 3.4 Ejemplo 2: Estimación de Pi (Monte Carlo)

Este ejemplo no requiere datos de entrada — genera los puntos aleatorios directamente:

```bash
docker exec -it namenode bash -c "
echo '=== Pi con 4 Mappers y 1000 muestras cada uno ==='
yarn jar \$HADOOP_HOME/share/hadoop/mapreduce/hadoop-mapreduce-examples-*.jar pi 4 1000

echo ''
echo '=== Pi con más precisión: 8 Mappers, 10000 muestras ==='
yarn jar \$HADOOP_HOME/share/hadoop/mapreduce/hadoop-mapreduce-examples-*.jar pi 8 10000
"
```

El resultado se acerca más a π (3.14159...) cuantas más muestras uses.

---

## 3.5 Hadoop Streaming: MapReduce en Python

**Hadoop Streaming** permite escribir Mappers y Reducers en **cualquier lenguaje** que lea de stdin y escriba a stdout. Es la forma más accesible de escribir jobs personalizados.

### Cómo funciona

```
HDFS ──→ [Mapper.py] ──→ (clave\tvalor\n por stdout) ──→ [Reducer.py] ──→ HDFS
         lee stdin                                          lee stdin
```

### Job 1: Contar palabras en Python

```bash
docker exec -it namenode bash -c "
# ── MAPPER ─────────────────────────────────────────────────────
cat <<'PYEOF' > /tmp/mapper_wc.py
#!/usr/bin/env python3
import sys

for linea in sys.stdin:
    linea = linea.strip().lower()
    palabras = linea.split()
    for palabra in palabras:
        # Remover puntuación básica
        palabra = palabra.strip('.,;:!?()')
        if palabra:
            print(f'{palabra}\t1')
PYEOF
chmod +x /tmp/mapper_wc.py

# ── REDUCER ────────────────────────────────────────────────────
cat <<'PYEOF' > /tmp/reducer_wc.py
#!/usr/bin/env python3
import sys

palabra_actual = None
conteo = 0

for linea in sys.stdin:
    linea = linea.strip()
    palabra, cuenta = linea.rsplit('\t', 1)
    cuenta = int(cuenta)

    if palabra == palabra_actual:
        conteo += cuenta
    else:
        if palabra_actual:
            print(f'{palabra_actual}\t{conteo}')
        palabra_actual = palabra
        conteo = cuenta

if palabra_actual:
    print(f'{palabra_actual}\t{conteo}')
PYEOF
chmod +x /tmp/reducer_wc.py

# ── PRUEBA LOCAL (antes de enviar al cluster) ───────────────────
echo 'Prueba local del mapper y reducer:'
echo 'hello world hello hadoop world' | python3 /tmp/mapper_wc.py | sort | python3 /tmp/reducer_wc.py

# ── SUBIR SCRIPTS AL NAMENODE ───────────────────────────────────
# Ya están en /tmp del contenedor, los usaremos con -files
echo 'Scripts listos.'
"
```

### Ejecutar con Hadoop Streaming

```bash
docker exec -it namenode bash -c "
# Limpiar output si existe
hdfs dfs -rm -r /streaming/output 2>/dev/null || true
hdfs dfs -mkdir -p /streaming/input

# Subir datos de entrada
hdfs dfs -put /tmp/don_quijote.txt /streaming/input/ 2>/dev/null || true
hdfs dfs -put /tmp/el_aleph.txt /streaming/input/ 2>/dev/null || true

echo '=== Ejecutando Streaming WordCount en Python ==='
yarn jar \$HADOOP_HOME/share/hadoop/tools/lib/hadoop-streaming-*.jar \
    -files /tmp/mapper_wc.py,/tmp/reducer_wc.py \
    -mapper mapper_wc.py \
    -reducer reducer_wc.py \
    -input /streaming/input \
    -output /streaming/output

echo ''
echo '=== Resultado ==='
hdfs dfs -cat /streaming/output/part-00000 | sort -k2 -rn | head -20
"
```

### Job 2: Análisis de Logs en Python (más complejo)

```bash
docker exec -it namenode bash -c "
# ── MAPPER: Extrae nivel de log y fecha ────────────────────────
cat <<'PYEOF' > /tmp/mapper_logs.py
#!/usr/bin/env python3
import sys
import re

# Formato: 2026-02-01 10:00:01 ERROR: mensaje
patron = re.compile(r'(\d{4}-\d{2}-\d{2}) \d{2}:\d{2}:\d{2} (\w+):')

for linea in sys.stdin:
    linea = linea.strip()
    match = patron.match(linea)
    if match:
        fecha = match.group(1)
        nivel = match.group(2)
        # Clave compuesta: fecha+nivel → para agrupar por ambos
        print(f'{fecha}\t{nivel}\t1')
PYEOF
chmod +x /tmp/mapper_logs.py

# ── REDUCER: Cuenta ocurrencias por fecha y nivel ──────────────
cat <<'PYEOF' > /tmp/reducer_logs.py
#!/usr/bin/env python3
import sys

clave_actual = None
conteo = 0

for linea in sys.stdin:
    partes = linea.strip().split('\t')
    if len(partes) != 3:
        continue
    fecha, nivel, cuenta = partes
    clave = f'{fecha}|{nivel}'
    cuenta = int(cuenta)

    if clave == clave_actual:
        conteo += cuenta
    else:
        if clave_actual:
            f, n = clave_actual.split('|')
            print(f'{f}\t{n}\t{conteo}')
        clave_actual = clave
        conteo = cuenta

if clave_actual:
    f, n = clave_actual.split('|')
    print(f'{f}\t{n}\t{conteo}')
PYEOF
chmod +x /tmp/reducer_logs.py

# Limpiar output
hdfs dfs -rm -r /logs/analisis_output 2>/dev/null || true

echo '=== Analizando logs con MapReduce ==='
yarn jar \$HADOOP_HOME/share/hadoop/tools/lib/hadoop-streaming-*.jar \
    -files /tmp/mapper_logs.py,/tmp/reducer_logs.py \
    -mapper mapper_logs.py \
    -reducer reducer_logs.py \
    -input /logs/raw/2026/02 \
    -output /logs/analisis_output

echo ''
echo '=== Resumen de logs por fecha y nivel ==='
echo 'Fecha         Nivel  Ocurrencias'
hdfs dfs -cat /logs/analisis_output/part-00000
"
```

---

## 3.6 Análisis de Ventas con MapReduce

Un ejemplo más cercano a producción: calcular ventas totales por ciudad.

```bash
docker exec -it namenode bash -c "
# ── MAPPER: Lee CSV de ventas, emite (ciudad, ingreso) ─────────
cat <<'PYEOF' > /tmp/mapper_ventas.py
#!/usr/bin/env python3
import sys

for linea in sys.stdin:
    linea = linea.strip()
    if linea.startswith('fecha'):  # saltar header
        continue
    partes = linea.split(',')
    if len(partes) == 5:
        fecha, producto, cantidad, precio, ciudad = partes
        try:
            ingreso = int(cantidad) * int(precio)
            print(f'{ciudad}\t{ingreso}')
        except ValueError:
            pass
PYEOF

# ── REDUCER: Suma ingresos por ciudad ──────────────────────────
cat <<'PYEOF' > /tmp/reducer_ventas.py
#!/usr/bin/env python3
import sys

ciudad_actual = None
total = 0

for linea in sys.stdin:
    linea = linea.strip()
    partes = linea.split('\t')
    if len(partes) != 2:
        continue
    ciudad, ingreso = partes
    ingreso = int(ingreso)

    if ciudad == ciudad_actual:
        total += ingreso
    else:
        if ciudad_actual:
            print(f'{ciudad_actual}\t\${total:,}')
        ciudad_actual = ciudad
        total = ingreso

if ciudad_actual:
    print(f'{ciudad_actual}\t\${total:,}')
PYEOF

chmod +x /tmp/mapper_ventas.py /tmp/reducer_ventas.py

# Limpiar output
hdfs dfs -rm -r /ventas/output 2>/dev/null || true

echo '=== Calculando ventas totales por ciudad ==='
yarn jar \$HADOOP_HOME/share/hadoop/tools/lib/hadoop-streaming-*.jar \
    -files /tmp/mapper_ventas.py,/tmp/reducer_ventas.py \
    -mapper mapper_ventas.py \
    -reducer reducer_ventas.py \
    -input /ventas/raw/ \
    -output /ventas/output \
    -jobconf mapreduce.job.reduces=1

echo ''
echo '=== Ventas Totales por Ciudad ==='
hdfs dfs -cat /ventas/output/part-00000 | sort -t\$'\\t' -k2 -rn
"
```

---

## 3.7 YARN: Gestión de Recursos

### Monitorear jobs en tiempo real

```bash
# Ver jobs activos
docker exec namenode yarn application -list

# Ver historial de todos los jobs
docker exec namenode yarn application -list -appStates ALL

# Ver logs de un job (reemplaza <APP_ID> con el ID real del job)
# docker exec namenode yarn logs -applicationId application_XXXXX_0001

# Ver estado de los nodos YARN
docker exec namenode yarn node -list -all
```

### Configuración de recursos

Tu cluster tiene configurado en `yarn-site.xml`:

- **Memoria por NodeManager**: 2048 MB
- **Memoria mínima por container**: 256 MB
- **Memoria máxima por container**: 2048 MB

```bash
# Ver la configuración de recursos en tiempo real
docker exec namenode bash -c "
    yarn node -list -all | grep -E '(RUNNING|Memory)'
"

# Ver desde la Web UI: http://localhost:8088/cluster/nodes
```

### Ajustar recursos de un job específico

```bash
# Ejemplo: ejecutar WordCount con recursos más bajos
docker exec namenode bash -c "
    hdfs dfs -rm -r /wordcount/output 2>/dev/null || true

    yarn jar \$HADOOP_HOME/share/hadoop/mapreduce/hadoop-mapreduce-examples-*.jar \
        wordcount \
        -Dmapreduce.map.memory.mb=256 \
        -Dmapreduce.reduce.memory.mb=256 \
        -Dmapreduce.job.maps=2 \
        -Dmapreduce.job.reduces=1 \
        /wordcount/input \
        /wordcount/output
"
```

---

## Resumen del Módulo 3

| Habilidad                    | Herramienta                                                      |
| ---------------------------- | ---------------------------------------------------------------- |
| Ejecutar jobs incluidos      | `yarn jar hadoop-mapreduce-examples-*.jar <job>`                 |
| Escribir MapReduce en Python | Hadoop Streaming + mapper.py + reducer.py                        |
| Monitorear jobs              | `yarn application -list -appStates ALL`                          |
| Ajustar recursos             | `-Dmapreduce.map.memory.mb=N`                                    |
| Ver logs                     | Web UI http://localhost:8088 + JobHistory http://localhost:19888 |

**→ Siguiente módulo:** [Módulo 4: Administración del Cluster](./modulo-04-administracion.md)
