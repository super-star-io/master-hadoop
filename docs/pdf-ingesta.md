# Manual de Ingestión de PDFs en Hive

Guía completa para cargar libros/documentos PDF en HDFS y consultarlos con SQL desde Hive o Hue.

---

## Arquitectura del pipeline

```
Tu Mac
  └─► PDF(s)
        └─► pdf_ingest.py  (extrae texto página por página)
              └─► CSV local  (separador |, una fila por página)
                    └─► HDFS: /user/hive/warehouse/libros.db/contenido/
                          └─► Hive tabla: libros.contenido
                                └─► Consultas SQL en Hue (http://localhost:8889)
```

---

## Tabla Hive — `libros.contenido`

Ya está creada en el cluster. Esquema:

| Columna         | Tipo   | Descripción                    |
| --------------- | ------ | ------------------------------ |
| `titulo`        | STRING | Nombre del libro (sin `.pdf`)  |
| `archivo`       | STRING | Nombre del archivo original    |
| `pagina`        | INT    | Número de página               |
| `total_paginas` | INT    | Total de páginas del documento |
| `texto`         | STRING | Texto completo de esa página   |
| `fecha_ingesta` | STRING | Timestamp de la carga          |

**Ubicación en HDFS:** `hdfs://namenode:8020/user/hive/warehouse/libros.db/contenido/`

---

## Paso 1 — Instalar dependencias (solo la primera vez)

```bash
pip install pdfminer.six
```

> El script `pdf_ingest.py` está en la carpeta `scripts/` del proyecto.
> Ejecuta siempre desde la raíz del proyecto (`/Users/starla-io/projects/hadoop/`).

---

## Paso 2 — Cargar un PDF

### Un solo libro

```bash
python3 scripts/pdf_ingest.py /ruta/a/mi-libro.pdf
```

### Varios libros a la vez

```bash
python3 scripts/pdf_ingest.py libro1.pdf libro2.pdf libro3.pdf
```

### Todos los PDFs de una carpeta

```bash
python3 scripts/pdf_ingest.py /ruta/a/mis-libros/*.pdf
```

El script hace automáticamente:

1. ✅ Extrae texto página por página
2. ✅ Genera un CSV con separador `|`
3. ✅ Sube el CSV a HDFS
4. ✅ La tabla Hive lo lee de inmediato (tabla externa)

---

## Paso 3 — Verificar la carga

```bash
# Contar páginas cargadas
docker exec hiveserver2 beeline -u 'jdbc:hive2://localhost:10000' \
  -e 'SELECT titulo, COUNT(*) AS paginas FROM libros.contenido GROUP BY titulo;'

# Ver archivos en HDFS
docker exec namenode hdfs dfs -ls /user/hive/warehouse/libros.db/contenido/
```

---

## Paso 4 — Consultar en Hue

Abre **http://localhost:8889** → Editor → Hive y escribe tus consultas.

---

## Consultas SQL de ejemplo

### Ver todos los libros cargados

```sql
SELECT titulo, MAX(total_paginas) AS paginas, MIN(fecha_ingesta) AS cargado
FROM libros.contenido
GROUP BY titulo
ORDER BY titulo;
```

### Buscar un término en todos los libros

```sql
SELECT titulo, pagina, texto
FROM libros.contenido
WHERE LOWER(texto) LIKE '%machine learning%'
ORDER BY titulo, pagina
LIMIT 20;
```

### Buscar en un libro específico

```sql
SELECT pagina, texto
FROM libros.contenido
WHERE titulo = 'nombre-de-mi-libro'
  AND LOWER(texto) LIKE '%redes neuronales%'
ORDER BY pagina;
```

### Top 10 páginas más densas en texto

```sql
SELECT titulo, pagina, LENGTH(texto) AS caracteres
FROM libros.contenido
ORDER BY caracteres DESC
LIMIT 10;
```

### Estadísticas por libro

```sql
SELECT
    titulo,
    MAX(total_paginas)         AS total_paginas,
    COUNT(*)                   AS paginas_con_texto,
    AVG(LENGTH(texto))         AS promedio_chars_por_pagina,
    SUM(LENGTH(texto))         AS total_chars
FROM libros.contenido
GROUP BY titulo
ORDER BY total_chars DESC;
```

### Buscar coincidencias en múltiples términos

```sql
SELECT titulo, pagina, texto
FROM libros.contenido
WHERE LOWER(texto) LIKE '%hadoop%'
   OR LOWER(texto) LIKE '%spark%'
   OR LOWER(texto) LIKE '%mapreduce%'
ORDER BY titulo, pagina
LIMIT 30;
```

---

## ⚠️ PDFs de solo imágenes (sin texto seleccionable)

Si tu PDF es un escáner o imagen, el script no extraerá texto. Debes pre-procesarlos con OCR:

```bash
# Instalar OCR (solo una vez)
brew install tesseract tesseract-lang
pip install pytesseract pdf2image Pillow

# Convertir PDF de imagen a PDF con texto (OCR)
python3 - << 'EOF'
import pdf2image, pytesseract, os
from PIL import Image

pdf_path = "mi-libro-escaneado.pdf"
imagenes = pdf2image.convert_from_path(pdf_path, dpi=300)
texto_total = []
for i, img in enumerate(imagenes):
    texto = pytesseract.image_to_string(img, lang='spa+eng')
    texto_total.append(texto)
    print(f"Página {i+1}/{len(imagenes)} procesada")

with open("mi-libro-escaneado.txt", "w") as f:
    f.write("\n".join(texto_total))
print("OCR completado: mi-libro-escaneado.txt")
EOF
```

Luego carga el TXT en Hive manualmente:

```bash
# Subir TXT a HDFS
docker cp mi-libro.txt namenode:/tmp/
docker exec namenode hdfs dfs -put /tmp/mi-libro.txt \
  /user/hive/warehouse/libros.db/contenido/mi-libro.csv
```

---

## Gestión de datos

### Eliminar un libro de Hive

```bash
# 1. Borrar el archivo CSV de HDFS
docker exec namenode hdfs dfs -rm \
  /user/hive/warehouse/libros.db/contenido/nombre-del-libro.csv

# 2. Verificar (la tabla actualiza automáticamente)
docker exec hiveserver2 beeline -u 'jdbc:hive2://localhost:10000' \
  -e 'SELECT titulo, COUNT(*) FROM libros.contenido GROUP BY titulo;'
```

### Recargar un libro actualizado

```bash
# El script usa -put -f (force), simplemente vuelve a ejecutarlo:
python3 scripts/pdf_ingest.py mi-libro.pdf
```

---

## Troubleshooting

| Error                                      | Causa                | Solución                                           |
| ------------------------------------------ | -------------------- | -------------------------------------------------- |
| `ModuleNotFoundError: pdfminer`            | Falta la dependencia | `pip install pdfminer.six`                         |
| `Sin texto extraído`                       | PDF de imágenes      | Usar flujo OCR (ver sección anterior)              |
| `Error: container namenode is not running` | Cluster parado       | `docker compose up -d namenode hiveserver2`        |
| `Connection refused :10000`                | HiveServer2 no listo | Esperar ~2min y reintentar                         |
| Texto con caracteres extraños              | Encoding del PDF     | Script normaliza automáticamente, resultado normal |
