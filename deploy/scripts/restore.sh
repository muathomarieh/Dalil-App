#!/usr/bin/env bash
# Restore a database from the off-server backups. SAFE BY DEFAULT: it restores into a NEW scratch
# database and leaves the live one untouched. Swapping the restored copy in is a separate, confirmed
# step, and the replaced database is kept (renamed), never dropped.
#
#   ./scripts/restore.sh --list dalil                 list dalil's snapshots (ids, dates)
#   ./scripts/restore.sh dalil                        restore the latest snapshot into dalil_restore_<time>
#   ./scripts/restore.sh dalil 1a2b3c4d               restore a specific snapshot id
#   ./scripts/restore.sh dalil latest --swap          restore, then swap it in (asks to confirm)
#   ./scripts/restore.sh dalil --use dalil_restore_20261103_0412   swap in an already-restored copy
#   Options: --service <compose-service>  app to stop during the swap (default: <db>-api)
#
# The swap stops the app for a few seconds, renames  dalil -> dalil_before_restore_<time>  and
# dalil_restore_<time> -> dalil, then starts the app again. Drop the old copy once you are happy:
#   docker compose exec postgres psql -U postgres -c 'DROP DATABASE "dalil_before_restore_<time>"'
set -euo pipefail
# shellcheck source=SCRIPTDIR/lib.sh
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

usage() { sed -n '2,17p' "$0" >&2; exit 2; }

db=""
snapshot="latest"
swap="no"
use_existing=""
service=""
list_only="no"

while [[ $# -gt 0 ]]; do
    case "$1" in
        --list) list_only="yes"; shift ;;
        --swap) swap="yes"; shift ;;
        --use) use_existing="${2:?--use needs a database name}"; swap="yes"; shift 2 ;;
        --service) service="${2:?--service needs a compose service name}"; shift 2 ;;
        -h | --help) usage ;;
        -*) die "unknown option $1" ;;
        *)
            if [[ -z "$db" ]]; then db="$1"; else snapshot="$1"; fi
            shift
            ;;
    esac
done

require_docker
require_stack_files

if [[ "$list_only" == "yes" ]]; then
    exec "${SCRIPT_DIR}/backup-now.sh" --list ${db:+"$db"}
fi

[[ "$db" =~ ^[a-z][a-z0-9_]{1,30}$ ]] || usage
[[ "$snapshot" =~ ^[A-Za-z0-9]+$ ]] || die "snapshot must be an id from --list, or 'latest'"
service="${service:-${db}-api}"
stamp="$(date +%Y%m%d_%H%M%S)"

dc up -d postgres >/dev/null
wait_postgres

db_exists() { [[ "$(psql_super -At -c "SELECT 1 FROM pg_database WHERE datname = '$1'")" == "1" ]]; }

restore_into_scratch() {
    local scratch="${db}_restore_${stamp}"
    [[ -n "$(env_get RESTIC_REPOSITORY)" ]] || die "backups are not configured in ${STACK_DIR}/.env"
    dc up -d --build backup >/dev/null

    info "creating scratch database ${scratch}"
    psql_super -c "CREATE DATABASE \"${scratch}\" OWNER \"${db}\"" \
        || die "could not create ${scratch} (does the role '${db}' exist? ./scripts/create-app-db.sh ${db})"
    psql_super -c "REVOKE ALL ON DATABASE \"${scratch}\" FROM PUBLIC"

    info "restoring snapshot '${snapshot}' of ${db} into ${scratch}"
    if ! dc exec -T backup backup.sh dump "$db" "$snapshot" \
        | dc exec -T postgres pg_restore -U postgres --no-owner --role="$db" --exit-on-error -d "$scratch"; then
        warn "restore failed; dropping ${scratch}"
        psql_super -c "DROP DATABASE IF EXISTS \"${scratch}\"" || true
        die "restore failed (wrong snapshot id? run: ./scripts/restore.sh --list ${db})"
    fi

    psql_super -d "$scratch" -c "ANALYZE"
    ok "restored into ${scratch}. Approximate row counts:"
    dc exec -T postgres psql -U postgres -d "$scratch" -X -c \
        "SELECT relname AS table, n_live_tup AS rows FROM pg_stat_user_tables ORDER BY relname"
    restored="$scratch"
}

swap_in() { # <scratch-db>
    local scratch="$1" old="${db}_before_restore_${stamp}"
    db_exists "$scratch" || die "database ${scratch} does not exist"
    echo
    warn "This replaces the LIVE database '${db}' with '${scratch}'."
    warn "The app '${service}' will be stopped for a few seconds. The current data is kept as '${old}'."
    confirm "Type the database name (${db}) to continue:" "$db" || die "aborted - nothing changed"

    info "stopping ${service}"
    dc stop "$service" || warn "could not stop ${service} (not running?)"

    info "swapping databases"
    psql_super <<SQL
SELECT pg_terminate_backend(pid) FROM pg_stat_activity
 WHERE datname IN ('${db}', '${scratch}') AND pid <> pg_backend_pid();
ALTER DATABASE "${db}" RENAME TO "${old}";
ALTER DATABASE "${scratch}" RENAME TO "${db}";
SQL

    info "starting ${service}"
    dc up -d --no-deps "$service"
    local id
    id="$(dc ps -q "$service" | head -n 1)"
    if [[ -n "$id" ]] && wait_healthy "$id" 180; then
        ok "${service} is healthy on the restored database"
    else
        warn "${service} is not healthy. To undo the swap:"
        warn "  docker compose stop ${service}"
        warn "  docker compose exec postgres psql -U postgres -c 'ALTER DATABASE \"${db}\" RENAME TO \"${scratch}\"' -c 'ALTER DATABASE \"${old}\" RENAME TO \"${db}\"'"
        warn "  docker compose up -d ${service}"
        exit 1
    fi
    echo
    info "previous data kept as '${old}'. Drop it when you are sure:"
    echo "  docker compose exec postgres psql -U postgres -c 'DROP DATABASE \"${old}\"'"
}

restored=""
if [[ -n "$use_existing" ]]; then
    swap_in "$use_existing"
    exit 0
fi

restore_into_scratch
if [[ "$swap" == "yes" ]]; then
    swap_in "$restored"
else
    echo
    info "The live database was NOT changed. Next steps:"
    echo "  inspect:  docker compose exec postgres psql -U postgres -d ${restored}"
    echo "  swap in:  ./scripts/restore.sh ${db} --use ${restored}"
    echo "  discard:  docker compose exec postgres psql -U postgres -c 'DROP DATABASE \"${restored}\"'"
fi
