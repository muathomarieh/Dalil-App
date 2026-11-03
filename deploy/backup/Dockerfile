# Backup sidecar: PostgreSQL 18 client tools (must be >= the server version) + restic.
FROM postgres:18-alpine

RUN apk add --no-cache bash restic curl tzdata ca-certificates \
    && restic version

COPY backup.sh /usr/local/bin/backup.sh
RUN chmod 0755 /usr/local/bin/backup.sh

ENTRYPOINT ["/usr/local/bin/backup.sh"]
CMD ["daemon"]
