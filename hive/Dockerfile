# ──────────────────────────────────────────────────────────────────
# Apache Hive 3.1.3 on eclipse-temurin:8-jdk
#   - Same base as the Hadoop image for compatibility
#   - PostgreSQL JDBC driver for Hive Metastore
#   - Hive configured to connect to the existing Hadoop cluster
# ──────────────────────────────────────────────────────────────────
FROM eclipse-temurin:8-jdk

ENV HIVE_VERSION=3.1.3
ENV HIVE_HOME=/opt/hive
ENV HIVE_CONF_DIR=$HIVE_HOME/conf

ENV HADOOP_VERSION=3.3.6
ENV HADOOP_HOME=/opt/hadoop
ENV HADOOP_CONF_DIR=$HADOOP_HOME/etc/hadoop

ENV PATH=$HIVE_HOME/bin:$HADOOP_HOME/bin:$PATH
ENV JAVA_HOME=/opt/java/openjdk

# Install required system packages
RUN apt-get update && \
    apt-get install -y \
    curl \
    wget \
    netcat-traditional \
    procps && \
    rm -rf /var/lib/apt/lists/*

# ── Install Hadoop (same version as the cluster) ─────────────────
RUN wget -q https://archive.apache.org/dist/hadoop/common/hadoop-${HADOOP_VERSION}/hadoop-${HADOOP_VERSION}.tar.gz && \
    tar -xzf hadoop-${HADOOP_VERSION}.tar.gz -C /opt && \
    mv /opt/hadoop-${HADOOP_VERSION} ${HADOOP_HOME} && \
    rm hadoop-${HADOOP_VERSION}.tar.gz

# ── Install Apache Hive ──────────────────────────────────────────
RUN wget -q https://archive.apache.org/dist/hive/hive-${HIVE_VERSION}/apache-hive-${HIVE_VERSION}-bin.tar.gz && \
    tar -xzf apache-hive-${HIVE_VERSION}-bin.tar.gz -C /opt && \
    mv /opt/apache-hive-${HIVE_VERSION}-bin ${HIVE_HOME} && \
    rm apache-hive-${HIVE_VERSION}-bin.tar.gz

# ── Remove conflicting Guava (Hive ships older, Hadoop needs newer) ─
RUN rm -f ${HIVE_HOME}/lib/guava-*.jar && \
    cp ${HADOOP_HOME}/share/hadoop/common/lib/guava-*.jar ${HIVE_HOME}/lib/

# ── PostgreSQL JDBC Driver (for HiveMetaStore) ───────────────────
RUN wget -q https://jdbc.postgresql.org/download/postgresql-42.7.3.jar \
    -O ${HIVE_HOME}/lib/postgresql-jdbc.jar

# ── Copy Hadoop client config (will be overridden by volume/env) ─
COPY config/core-site.xml    ${HADOOP_CONF_DIR}/core-site.xml
COPY config/hdfs-site.xml    ${HADOOP_CONF_DIR}/hdfs-site.xml
COPY config/yarn-site.xml    ${HADOOP_CONF_DIR}/yarn-site.xml
COPY config/mapred-site.xml  ${HADOOP_CONF_DIR}/mapred-site.xml

# ── Copy Hive config & scripts ───────────────────────────────────
COPY hive/conf/hive-site.xml ${HIVE_CONF_DIR}/hive-site.xml
COPY hive/scripts/entrypoint-hive.sh /entrypoint-hive.sh
RUN chmod +x /entrypoint-hive.sh

# Create HDFS directories used by Hive (done at runtime in entrypoint)
RUN mkdir -p /tmp/hive && chmod 777 /tmp/hive

WORKDIR ${HIVE_HOME}
ENTRYPOINT ["/entrypoint-hive.sh"]
