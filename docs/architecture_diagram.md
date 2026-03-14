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

    %% Relaciones de Usuario
    Rel(user, hue, "Accede vía Navegador", "HTTP/8889")

    %% Relaciones de Hue
    Rel(hue, hiveserver2, "Envía queries SQL", "JDBC/HTTP (10001)")
    Rel(hue, namenode, "Explora archivos", "WebHDFS (9870)")
    Rel(hue, postgres, "Persistencia de usuario/sesión", "JDBC (5432)")

    %% Relaciones de Hive
    Rel(hiveserver2, metastore, "Consulta esquema", "Thrift (9083)")
    Rel(hiveserver2, namenode, "Lectura/Escritura de datos", "RPC (8020)")
    Rel(metastore, postgres, "Almacena metadatos", "JDBC (5432)")

    %% Relaciones de HDFS
    Rel(namenode, datanode1, "Coordina bloques", "HDFS Protocol")
    Rel(namenode, datanode2, "Coordina bloques", "HDFS Protocol")

    %% Relaciones de YARN
    Rel(rm, nm, "Asigna contenedores", "YARN Protocol")

    %% Ingesta
    Rel(ingest_script, namenode, "Sube CSVs procesados", "Docker exec / HDFS CLI")
    Rel(ingest_script, hiveserver2, "Sincroniza tablas", "Beeline / JDBC")
```