#!/usr/bin/env bash
# Follow container logs (Ctrl+C to stop).
#
#   ./scripts/logs.sh                    every service
#   ./scripts/logs.sh dalil-api          one service (dalil-api | caddy | postgres | backup)
#   ./scripts/logs.sh dalil-api --since 2h
#   TAIL=1000 ./scripts/logs.sh caddy    more history
#   ./scripts/logs.sh --status           what is running, health, memory/CPU
set -euo pipefail
# shellcheck source=SCRIPTDIR/lib.sh
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

require_docker
require_stack_files

if [[ "${1:-}" == "--status" ]]; then
    dc ps
    echo
    docker stats --no-stream --format 'table {{.Name}}\t{{.CPUPerc}}\t{{.MemUsage}}\t{{.MemPerc}}'
    echo
    df -h / | tail -n 1 | awk '{print "disk: " $3 " used of " $2 " (" $5 ")"}'
    exit 0
fi

exec docker compose --project-directory "$STACK_DIR" -f "$COMPOSE_FILE_PATH" \
    logs --follow --timestamps --tail "${TAIL:-200}" "$@"
