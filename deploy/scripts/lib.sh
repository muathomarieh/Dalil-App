#!/usr/bin/env bash
# Shared helpers for the scripts in this folder. Sourced, not executed.
# shellcheck disable=SC2034  # variables are used by the scripts that source this file

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
STACK_DIR="$(cd "${SCRIPT_DIR}/.." && pwd)"
COMPOSE_FILE_PATH="${STACK_DIR}/docker-compose.prod.yml"
STATE_DIR="${STACK_DIR}/.deploy"

if [[ -t 2 ]]; then
    C_RED=$'\033[31m' C_GREEN=$'\033[32m' C_YELLOW=$'\033[33m' C_BOLD=$'\033[1m' C_RESET=$'\033[0m'
else
    C_RED="" C_GREEN="" C_YELLOW="" C_BOLD="" C_RESET=""
fi

info() { printf '%s==>%s %s\n' "$C_BOLD" "$C_RESET" "$*" >&2; }
ok() { printf '%s OK%s %s\n' "$C_GREEN" "$C_RESET" "$*" >&2; }
warn() { printf '%sWARN%s %s\n' "$C_YELLOW" "$C_RESET" "$*" >&2; }
die() { printf '%sERROR%s %s\n' "$C_RED" "$C_RESET" "$*" >&2; exit 1; }

# docker compose, always against this stack regardless of the current directory.
dc() {
    docker compose --project-directory "$STACK_DIR" -f "$COMPOSE_FILE_PATH" "$@"
}

require_docker() {
    command -v docker >/dev/null 2>&1 || die "docker is not installed (run scripts/bootstrap-server.sh first)"
    docker info >/dev/null 2>&1 || die "cannot talk to Docker - is your user in the 'docker' group? (log out and back in)"
}

# shellcheck disable=SC2120  # extra files are optional
require_stack_files() {
    [[ -f "${STACK_DIR}/.env" ]] || die "${STACK_DIR}/.env is missing - copy stack.env.example to .env and fill it in"
    local f
    for f in "$@"; do
        [[ -f "${STACK_DIR}/${f}" ]] || die "${STACK_DIR}/${f} is missing (see docs/DEPLOYMENT.md)"
    done
}

# Read KEY from a dotenv file without executing it (values may contain $, /, + ...).
env_get() { # <key> [file]
    local key="$1" file="${2:-${STACK_DIR}/.env}" line
    line="$(grep -E "^${key}=" "$file" 2>/dev/null | tail -n 1 || true)"
    line="${line#*=}"
    line="${line%\"}"; line="${line#\"}"
    line="${line%\'}"; line="${line#\'}"
    printf '%s' "$line"
}

# Set KEY=value in a dotenv file (replace the line or append it).
env_set() { # <key> <value> [file]
    local key="$1" value="$2" file="${3:-${STACK_DIR}/.env}" tmp
    tmp="$(mktemp "${file}.XXXXXX")"
    if grep -qE "^${key}=" "$file"; then
        awk -v k="$key" -v v="$value" 'index($0, k "=") == 1 { print k "=" v; next } { print }' "$file" >"$tmp"
    else
        cat "$file" >"$tmp"
        printf '%s=%s\n' "$key" "$value" >>"$tmp"
    fi
    chmod --reference="$file" "$tmp" 2>/dev/null || chmod 600 "$tmp"
    mv "$tmp" "$file"
}

# Wait until a container reports healthy. Fails fast if it exits.
wait_healthy() { # <container-id> [timeout-seconds]
    local id="$1" timeout="${2:-120}" waited=0 status
    while ((waited < timeout)); do
        status="$(docker inspect -f '{{if .State.Health}}{{.State.Health.Status}}{{else}}{{.State.Status}}{{end}}' "$id" 2>/dev/null || echo missing)"
        case "$status" in
            healthy | running) return 0 ;;
            unhealthy | exited | dead | missing) return 1 ;;
        esac
        sleep 2
        waited=$((waited + 2))
    done
    return 1
}

wait_postgres() {
    local i
    for i in $(seq 1 60); do
        if dc exec -T postgres pg_isready -U postgres -d postgres >/dev/null 2>&1; then
            return 0
        fi
        sleep 2
        [[ $i -eq 1 ]] && info "waiting for postgres..."
    done
    die "postgres did not become ready (./scripts/logs.sh postgres)"
}

# psql as superuser inside the postgres container (local socket, no password needed).
psql_super() {
    dc exec -T postgres psql -U postgres -d postgres -v ON_ERROR_STOP=1 -X -q "$@"
}

confirm() { # <prompt> <expected-answer>
    local reply
    read -r -p "$1 " reply
    [[ "$reply" == "$2" ]]
}
