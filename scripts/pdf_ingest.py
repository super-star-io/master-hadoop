#!/usr/bin/env python3
"""
pdf_ingest.py — Extrae texto de PDFs y los carga en HDFS para consulta con Hive
Uso:   python3 pdf_ingest.py  libro.pdf  [libro2.pdf ...]
Deps:  pip install pdfminer.six
"""

import sys
import os
import csv
import subprocess
import datetime
import hashlib
from io import StringIO

# ── Dependencias ───────────────────────────────────────────────────────────────
try:
    from pdfminer.high_level import extract_pages
    from pdfminer.layout import LTTextContainer
except ImportError:
    print("ERROR: Instala dependencias con:  pip install pdfminer.six")
    sys.exit(1)

# ── Configuración ──────────────────────────────────────────────────────────────
HDFS_DIR      = "/user/hive/warehouse/libros.db/contenido"
HIVE_DB       = "libros"
HIVE_TABLE    = "contenido"
LOCAL_TMP_DIR = "/tmp/pdf_ingest"

# ── Funciones de utilidad ──────────────────────────────────────────────────────

def extraer_texto_pdf(pdf_path: str) -> list[dict]:
    """Extrae texto página por página de un PDF. Retorna lista de registros."""
    registros = []
    nombre_archivo = os.path.basename(pdf_path)
    titulo = os.path.splitext(nombre_archivo)[0]
    fecha_ingesta = datetime.datetime.now().strftime("%Y-%m-%d %H:%M:%S")

    print(f"  Extrayendo texto de: {nombre_archivo}")

    paginas = list(extract_pages(pdf_path))
    total_paginas = len(paginas)

    for num_pagina, pagina in enumerate(paginas, start=1):
        texto_pagina = []
        for elemento in pagina:
            if isinstance(elemento, LTTextContainer):
                texto = elemento.get_text().strip()
                if texto:
                    texto_pagina.append(texto)

        texto_completo = " ".join(texto_pagina)
        # Limpiar caracteres problemáticos para CSV/Hive
        texto_completo = (
            texto_completo
            .replace("\x00", "")      # null bytes
            .replace("\n", " ")       # saltos de línea → espacio
            .replace("\r", " ")
            .replace("|", " ")        # evitar conflicto con delimitador
            .replace('"', "'")        # comillas dobles → simples
        )
        texto_completo = " ".join(texto_completo.split())  # normalizar espacios

        if texto_completo:  # solo páginas con contenido
            registros.append({
                "titulo":        titulo,
                "archivo":       nombre_archivo,
                "pagina":        num_pagina,
                "total_paginas": total_paginas,
                "texto":         texto_completo,
                "fecha_ingesta": fecha_ingesta,
            })

        # Progreso
        if num_pagina % 10 == 0 or num_pagina == total_paginas:
            print(f"    Página {num_pagina}/{total_paginas}", end="\r")

    print(f"\n  ✓ {len(registros)} páginas extraídas de {total_paginas} totales")
    return registros


def escribir_csv(registros: list[dict], csv_path: str):
    """Escribe los registros en un CSV con separador | (pipe)."""
    campos = ["titulo", "archivo", "pagina", "total_paginas", "texto", "fecha_ingesta"]
    with open(csv_path, "w", newline="", encoding="utf-8") as f:
        writer = csv.DictWriter(f, fieldnames=campos, delimiter="|",
                                quoting=csv.QUOTE_MINIMAL)
        writer.writerows(registros)
    size_kb = os.path.getsize(csv_path) / 1024
    print(f"  ✓ CSV generado: {csv_path} ({size_kb:.1f} KB)")


def hdfs_cmd(*args) -> str:
    """Ejecuta un comando hdfs dentro del contenedor namenode."""
    cmd = ["docker", "exec", "namenode", "hdfs", "dfs"] + list(args)
    result = subprocess.run(cmd, capture_output=True, text=True)
    if result.returncode != 0 and "-mkdir" not in args[0]:
        raise RuntimeError(f"HDFS error: {result.stderr.strip()}")
    return result.stdout.strip()


def subir_a_hdfs(csv_path: str, nombre_archivo: str):
    """Copia el CSV al contenedor namenode y luego lo sube a HDFS."""
    # 1. Asegurar que el directorio HDFS existe
    hdfs_cmd("-mkdir", "-p", HDFS_DIR)

    # 2. Crear un nombre seguro (sin espacios) para el contenedor y HDFS
    # Hive leerá cualquier archivo en el directorio, el nombre no importa
    safe_name = f"ingest_{hashlib.md5(csv_path.encode()).hexdigest()[:12]}.csv"
    dest_en_container = f"/tmp/{safe_name}"
    hdfs_dest = f"{HDFS_DIR}/{safe_name}"

    # 1. Copiar CSV al contenedor namenode
    subprocess.run(
        ["docker", "cp", csv_path, f"namenode:{dest_en_container}"],
        check=True
    )
    print(f"  ✓ CSV copiado al contenedor namenode")

    # 2. Subir de namenode a HDFS
    subprocess.run(
        ["docker", "exec", "namenode", "hdfs", "dfs",
         "-put", "-f", dest_en_container, hdfs_dest],
        check=True
    )

    # 3. Limpiar temporal en el contenedor
    subprocess.run(
        ["docker", "exec", "namenode", "rm", dest_en_container],
        check=True
    )

    print(f"  ✓ Archivo subido a HDFS: {hdfs_dest}")
    return hdfs_dest


def ejecutar_hive(sql: str):
    """Ejecuta SQL en HiveServer2 vía Beeline."""
    cmd = [
        "docker", "exec", "hiveserver2",
        "beeline", "-u", "jdbc:hive2://localhost:10001/default;transportMode=http;httpPath=cliservice",
        "--silent=true", "-e", sql
    ]
    result = subprocess.run(cmd, capture_output=True, text=True, timeout=120)
    output = result.stdout + result.stderr
    # filtrar líneas ruidosas
    for line in output.splitlines():
        if any(x in line for x in ("INFO", "SLF4J", "Session")):
            continue
        if line.strip():
            print(f"    {line}")


# ── Main ───────────────────────────────────────────────────────────────────────

def main():
    pdfs = []
    # If no arguments, look in ./files
    if len(sys.argv) < 2:
        default_dir = "./files"
        if os.path.exists(default_dir):
            print(f"  ℹ No se proporcionaron archivos, buscando en: {default_dir}")
            for f in os.listdir(default_dir):
                if f.lower().endswith(".pdf"):
                    pdfs.append(os.path.join(default_dir, f))
    else:
        # Check if argument is a directory or file
        for arg in sys.argv[1:]:
            if os.path.isdir(arg):
                for f in os.listdir(arg):
                    if f.lower().endswith(".pdf"):
                        pdfs.append(os.path.join(arg, f))
            elif os.path.isfile(arg):
                pdfs.append(arg)
            else:
                print(f"  ⚠ Ignorando ruta no válida: {arg}")

    if not pdfs:
        print("Uso: python3 pdf_ingest.py [archivo1.pdf | carpeta/ ...]")
        print("     Si no se proporcionan argumentos, se procesará la carpeta './files'")
        sys.exit(1)

    # Ordenar alfabéticamente para orden predecible
    pdfs.sort()

    os.makedirs(LOCAL_TMP_DIR, exist_ok=True)

    print("\n═══════════════════════════════════════════════")
    print("  PDF → HDFS → Hive Ingestion Pipeline")
    print("═══════════════════════════════════════════════\n")

    # Paso 1: Crear BD y tabla en Hive (idempotente)
    print("[ 1/3 ] Creando base de datos y tabla en Hive...")
    ddl = f"""
    CREATE DATABASE IF NOT EXISTS {HIVE_DB}
      COMMENT 'Base de datos para consulta de libros/PDFs'
      LOCATION 'hdfs://namenode:8020/user/hive/warehouse/libros.db';

    CREATE TABLE IF NOT EXISTS {HIVE_DB}.{HIVE_TABLE} (
        titulo        STRING    COMMENT 'Nombre del libro sin extensión',
        archivo       STRING    COMMENT 'Nombre del archivo PDF original',
        pagina        INT       COMMENT 'Número de página',
        total_paginas INT       COMMENT 'Total de páginas del documento',
        texto         STRING    COMMENT 'Texto extraído en esta página',
        fecha_ingesta STRING    COMMENT 'Timestamp de la carga'
    )
    COMMENT 'Contenido de libros extraído de PDFs'
    ROW FORMAT DELIMITED
      FIELDS TERMINATED BY '|'
    STORED AS TEXTFILE
    TBLPROPERTIES ('skip.header.line.count'='0');
    """
    ejecutar_hive(ddl)
    print("  ✓ Tabla libros.contenido lista\n")

    # Paso 2: Procesar cada PDF
    total_pdfs = len(pdfs)
    print(f"[ 2/3 ] Procesando {total_pdfs} PDF(s)...")
    archivos_csv = []
    
    for idx, pdf_path in enumerate(pdfs, start=1):
        print(f"\n  ▶ [{idx}/{total_pdfs}] {pdf_path}")
        try:
            registros = extraer_texto_pdf(pdf_path)
            if not registros:
                print(f"  ⚠ Sin texto extraído, ¿es un PDF de imágenes? Usa OCR.")
                continue

            nombre_base = os.path.splitext(os.path.basename(pdf_path))[0]
            # Usar hash del path para evitar colisiones si hay archivos con mismo nombre en carpetas distintas
            path_hash = hashlib.md5(pdf_path.encode()).hexdigest()[:8]
            csv_path = os.path.join(LOCAL_TMP_DIR, f"{nombre_base}_{path_hash}.csv")
            
            escribir_csv(registros, csv_path)
            hdfs_path = subir_a_hdfs(csv_path, nombre_base)
            archivos_csv.append((pdf_path, hdfs_path, len(registros)))
        except Exception as e:
            print(f"  ❌ Error procesando {pdf_path}: {e}")

    # Paso 3: Cargar datos en Hive
    print(f"\n[ 3/3 ] Cargando datos en Hive...")
    procesados = len(archivos_csv)
    total_paginas_batch = sum(r for _, _, r in archivos_csv)
    
    if procesados > 0:
        # En Hive, el comando REFRESH o simplemente contar sirve para ver el nuevo estado
        # Ya que es una tabla externa apuntando al directorio donde subimos los CSVs
        ejecutar_hive(f"SELECT COUNT(*) as total_paginas FROM {HIVE_DB}.{HIVE_TABLE};")
        print(f"\n  ✓ Ingestión completada: {total_paginas_batch} nuevas páginas ({procesados}/{total_pdfs} archivos exitosos)")

    print("\n═══════════════════════════════════════════════")
    print("  🎉 Pipeline completado. Haz tus consultas en:")
    print("     http://localhost:8889  (Hue — Editor SQL)")
    print("  SQL de ejemplo:")
    print(f"     SELECT titulo, pagina, texto FROM {HIVE_DB}.{HIVE_TABLE} WHERE texto LIKE '%machine learning%' LIMIT 10;")
    print("═══════════════════════════════════════════════\n")


if __name__ == "__main__":
    main()
