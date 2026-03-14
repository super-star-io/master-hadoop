FROM eclipse-temurin:8-jdk

# Variables de entorno
ENV HADOOP_VERSION=3.3.6
ENV HADOOP_HOME=/opt/hadoop
ENV HADOOP_CONF_DIR=$HADOOP_HOME/etc/hadoop
ENV PATH=$PATH:$HADOOP_HOME/bin:$HADOOP_HOME/sbin
ENV JAVA_HOME=/opt/java/openjdk

# Instalar dependencias
RUN apt-get update && \
    apt-get install -y \
    ssh \
    rsync \
    curl \
    wget \
    vim \
    net-tools \
    && rm -rf /var/lib/apt/lists/*

# Descargar e instalar Hadoop
RUN wget https://archive.apache.org/dist/hadoop/common/hadoop-${HADOOP_VERSION}/hadoop-${HADOOP_VERSION}.tar.gz && \
    tar -xzf hadoop-${HADOOP_VERSION}.tar.gz && \
    mv hadoop-${HADOOP_VERSION} ${HADOOP_HOME} && \
    rm hadoop-${HADOOP_VERSION}.tar.gz

# Configurar SSH sin password
RUN ssh-keygen -t rsa -P '' -f ~/.ssh/id_rsa && \
    cat ~/.ssh/id_rsa.pub >> ~/.ssh/authorized_keys && \
    chmod 0600 ~/.ssh/authorized_keys

# Configuración SSH
RUN echo "Host *" >> ~/.ssh/config && \
    echo "   StrictHostKeyChecking no" >> ~/.ssh/config && \
    echo "   UserKnownHostsFile=/dev/null" >> ~/.ssh/config

# Crear directorios necesarios
RUN mkdir -p ${HADOOP_HOME}/logs && \
    mkdir -p /hadoop/dfs/name && \
    mkdir -p /hadoop/dfs/data && \
    mkdir -p /hadoop/yarn/timeline

# Copiar archivos de configuración
COPY config/* ${HADOOP_CONF_DIR}/

# Copiar y registrar el script de entrypoint
COPY scripts/entrypoint.sh /entrypoint.sh
RUN chmod +x /entrypoint.sh

# Exponer puertos
# NameNode: 9870 (Web UI), 8020 (RPC)
# DataNode: 9864 (Web UI)
# ResourceManager: 8088 (Web UI)
# NodeManager: 8042 (Web UI)
# HistoryServer: 19888 (Web UI)
EXPOSE 9870 8020 9864 8088 8042 19888

WORKDIR ${HADOOP_HOME}

ENTRYPOINT ["/entrypoint.sh"]
