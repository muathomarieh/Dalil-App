#!/usr/bin/env bash
# Backup sidecar entrypoint (runs inside the `backup` container).
#
#   backup.sh daemon              nightly at $BACKUP_TIME: back up every database, apply retention
#   backup.sh once [db ...]       back up now (all databases, or only the ones named)
#   backup.sh snapshots [db]      list snapshots (optionally for one database)
#   backup.sh dump <db> [snap]    write a database dump (pg_dump -Fc) to stdout; snap defaults to latest
#   backup.sh check               verify repository integrity (also runs every Sunday)
#
# Each database is stored as `/<db>.dump` (pg_dump custom format) in a restic snapshot tagged
# `db:<db>`; roles/passwords as `/globals.sql` tagged `globals`. restic encrypts with
# $RESTIC_PASSWORD and deduplicates, so 14 daily + 8 weekly + 6 monthly copies cost little space.
set -euo pipefail

readonly HOST_TAG="stack"

log() { printf '%s [backup] %s\n' "$(date '+%Y-%m-%d %H:%M:%S %Z')" "$*" >&2; }
die() { log "ERROR: $*"; exit 1; }

ping_hc() { # $1 = "" | /start | /fail
    if [[ -n "${BACKUP_HEALTHCHECK_URL:-}" ]]; then
        curl -fsS -m 10 --retry 3 -o /dev/null "${BACKUP_HEALTHCHECK_URL}${1}" || log "healthcheck ping failed"
    fi
}

require_config() {
    [[ -n "${RESTIC_REPOSITORY:-}" ]] || die "RESTIC_REPOSITORY is not set in /srv/stack/.env"
    [[ -n "${RESTIC_PASSWORD:-}" ]] || die "RESTIC_PASSWORD is not set in /srv/stack/.env"
    [[ -n "${AWS_ACCESS_KEY_ID:-}" && -n "${AWS_SECRET_ACCESS_KEY:-}" ]] \
        || die "BACKUP_S3_ACCESS_KEY_ID / BACKUP_S3_SECRET_ACCESS_KEY are not set in /srv/stack/.env"
}

ensure_repo() {
    if ! restic cat config >/dev/null 2>&1; then
        log "initialising restic repository ${RESTIC_REPOSITORY}"
        restic init
    fi
}

list_databases() {
    psql -d postgres -AtX -v ON_ERROR_STOP=1 \
        -c "SELECT datname FROM pg_database WHERE NOT datistemplate AND datname <> 'postgres' ORDER BY 1"
}

backup_db() {
    local db="$1"
    log "backing up database ${db}"
    # --stdin-from-command: restic fails the snapshot if pg_dump exits non-zero (no silent empty dumps).
    restic backup --host "$HOST_TAG" --tag "db:${db}" --stdin-filename "${db}.dump" \
        --stdin-from-command -- pg_dump -Fc -d "$db"
}

backup_globals() {
    log "backing up roles (globals)"
    restic backup --host "$HOST_TAG" --tag globals --stdin-filename globals.sql \
        --stdin-from-command -- pg_dumpall --globals-only
}

apply_retention() {
    log "applying retention: ${BACKUP_KEEP_DAILY:-14} daily, ${BACKUP_KEEP_WEEKLY:-8} weekly, ${BACKUP_KEEP_MONTHLY:-6} monthly"
    restic forget --host "$HOST_TAG" --group-by host,tags \
        --keep-daily "${BACKUP_KEEP_DAILY:-14}" \
        --keep-weekly "${BACKUP_KEEP_WEEKLY:-8}" \
        --keep-monthly "${BACKUP_KEEP_MONTHLY:-6}" \
        --prune
}

run_backup() { # [db ...]
    require_config
    ensure_repo
    local dbs=("$@") failed=0 db
    if [[ ${#dbs[@]} -eq 0 ]]; then
        mapfile -t dbs < <(list_databases)
        backup_globals || failed=1
    fi
    for db in "${dbs[@]}"; do
        backup_db "$db" || { log "FAILED: ${db}"; failed=1; }
    done
    apply_retention || failed=1
    return "$failed"
}

nightly() {
    ping_hc /start
    if run_backup; then
        if [[ "$(date +%u)" == "7" ]]; then
            log "weekly integrity check"
            restic check --read-data-subset=5% || { ping_hc /fail; return 1; }
        fi
        log "nightly backup finished"
        ping_hc ""
    else
        log "nightly backup FAILED"
        ping_hc /fail
        return 1
    fi
}

daemon() {
    local at="${BACKUP_TIME:-03:30}" last_run=""
    [[ "$at" =~ ^[0-2][0-9]:[0-5][0-9]$ ]] || die "BACKUP_TIME must be HH:MM, got '${at}'"
    if [[ -z "${RESTIC_REPOSITORY:-}" ]]; then
        log "WARNING: backups are NOT configured (RESTIC_REPOSITORY empty). Sleeping."
    else
        log "scheduler started: nightly at ${at} (${TZ:-UTC})"
    fi
    while true; do
        if [[ -n "${RESTIC_REPOSITORY:-}" && "$(date +%H:%M)" == "$at" && "$last_run" != "$(date +%F)" ]]; then
            last_run="$(date +%F)"
            nightly || true
        fi
        sleep 20
    done
}

cmd="${1:-daemon}"
shift || true
case "$cmd" in
    daemon) daemon ;;
    once) run_backup "$@" ;;
    snapshots)
        require_config
        if [[ $# -gt 0 ]]; then restic snapshots --host "$HOST_TAG" --tag "db:$1"; else restic snapshots; fi
        ;;
    dump)
        require_config
        [[ $# -ge 1 ]] || die "usage: backup.sh dump <db> [snapshot-id|latest]"
        restic dump --host "$HOST_TAG" --tag "db:$1" "${2:-latest}" "/$1.dump"
        ;;
    check) require_config; restic check ;;
    *) die "unknown command '${cmd}' (daemon | once | snapshots | dump | check)" ;;
esac
