ARG BUILD_FROM=ghcr.io/usekaneo/kaneo:2.22.0
FROM ${BUILD_FROM}

USER root

# Bundled PostgreSQL (data lives in /data, so it is part of HA backups),
# plus su-exec to drop privileges and jq to read the app options.
RUN apk add --no-cache postgresql17 postgresql17-client su-exec jq \
  && mkdir -p /run/postgresql \
  && chown postgres:postgres /run/postgresql

ENV PATH="/usr/libexec/postgresql17:${PATH}"

COPY run.sh /run.sh
RUN chmod +x /run.sh

# The upstream healthcheck (GET /api/health on 5173) is kept.
CMD ["/run.sh"]
