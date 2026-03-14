# Hadoop + Hive + Hue Cluster

Este proyecto proporciona un entorno completo de Hadoop con Hive y Hue corriendo en contenedores Docker. Está diseñado para ser fácil de usar y permitir la ejecución de consultas SQL a través de la interfaz web de Hue.

## Requisitos

- [Docker Desktop](https://www.docker.com/products/docker-desktop/)
- Al menos 8GB de RAM asignados a Docker.

## Instrucciones de Inicio Rápido

### 1. Preparar archivos ejecutables

Asegúrate de que los scripts tengan permisos de ejecución:

```bash
chmod +x cleanup.sh scripts/*.sh
```

### 2. Iniciar el Clúster

Desde la raíz del proyecto, ejecuta:

```bash
docker compose up -d
```

### 3. Verificar el Estado

Puedes ver el estado de los servicios en el dashboard de Docker Desktop o mediante:

```bash
docker compose ps
```

_Nota: Hive y Hue pueden tardar un par de minutos en estar listos mientras se inicializan las bases de datos y el HDFS._

## Acceso a las Interfaces Web

| Servicio             | URL                                            | Credenciales           |
| :------------------- | :--------------------------------------------- | :--------------------- |
| **Hue (Editor SQL)** | [http://localhost:8889](http://localhost:8889) | `admin` / `hadoop2024` |
| **NameNode (HDFS)**  | [http://localhost:9870](http://localhost:9870) | -                      |
| **YARN Manager**     | [http://localhost:8088](http://localhost:8088) | -                      |

## Cómo correr una Query en Hue

1. Ingresa a [Hue](http://localhost:8889) con el usuario `admin` y contraseña `hadoop2024`.
2. En el panel de la izquierda, selecciona **Editor -> Hive**.
3. Escribe tu primera query, por ejemplo:
   ```sql
   CREATE TABLE personas (id INT, nombre STRING);
   INSERT INTO personas VALUES (1, 'Hadoop User');
   SELECT * FROM personas;
   ```
4. Haz clic en el botón de "Play" para ejecutar.

## Limpieza y Reinicio

Si deseas borrar todo el estado (datos en HDFS, bases de datos, etc.) para empezar de cero:

```bash
./cleanup.sh
```

## Troubleshooting

- **Hue no conecta a Hive:** Espera unos minutos más. HiveServer2 tarda en levantar. Verifica los logs con `docker logs -f hiveserver2`.
- **Error de memoria:** Hadoop consume bastantes recursos. Si los contenedores se mueren, aumenta el límite de RAM en los ajustes de Docker Desktop (recomendado 8GB+).
# master-hadoop
