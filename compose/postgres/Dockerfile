# Definition-store Postgres: 18 + pgvector + pg_cron (pg_trgm ships with Postgres).
FROM postgres:18-bookworm
RUN apt-get update && apt-get install -y --no-install-recommends \
      postgresql-18-pgvector postgresql-18-cron \
    && rm -rf /var/lib/apt/lists/*
COPY init.sh /docker-entrypoint-initdb.d/10-init.sh
