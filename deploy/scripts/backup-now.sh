#!/usr/bin/env bash
# Back up now (same as the nightly job), then list what is stored.
#
#   ./scripts/backup-now.sh            every database + roles, then apply retention
#   ./scripts/backup-now.sh dalil      only the dalil database
#   ./scripts/backup-now.sh --list     list snapshots only
set -euo pipefail
# shellcheck source=SCRIPTDIR/lib.sh
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

require_docker
require_stack_files
[[ -n "$(env_get RESTIC_REPOSITORY)" ]] || die "backups are not configured: set RESTIC_* and BACKUP_S3_* in ${STACK_DIR}/.env"

dc up -d --build backup >/dev/null

if [[ "${1:-}" == "--list" ]]; then
    dc exec -T backup backup.sh snapshots "${@:2}"
    exit 0
fi

info "backing up ${*:-all databases}"
dc exec -T backup backup.sh once "$@"
ok "backup finished"
dc exec -T backup backup.sh snapshots "$@" | tail -n 8
