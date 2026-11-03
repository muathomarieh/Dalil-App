#!/usr/bin/env bash
# Deploy the Dalil API with no downtime, and roll back automatically if the new version is unhealthy.
#
#   ./scripts/deploy.sh                          deploy DALIL_IMAGE from .env (pulls it)
#   ./scripts/deploy.sh ghcr.io/u/dalil-server:sha-abc1234   deploy that image
#   ./scripts/deploy.sh --build ~/Dalil/server   build the image on this server instead of pulling
#   ./scripts/deploy.sh --rollback               go back to the previously deployed image (no migrations)
#   ./scripts/deploy.sh --restart                same image, new containers (after editing dalil.env)
#   ./scripts/deploy.sh --infra-only             only (re)start caddy / postgres / backup
#   Flags: --skip-backup  --skip-migrate
#
# Steps: start infrastructure -> pull/build image -> pre-deploy backup -> migrations -> start the new
# container next to the old one -> wait for its /health -> stop the old one (Caddy load-balances
# across both meanwhile) -> record the image in .env. If the new container never becomes healthy it
# is removed and the old one keeps serving.
#
# Migrations are NOT rolled back automatically (that can lose data). Write migrations so the previous
# version still works with the new schema; if one goes wrong, restore the pre-deploy backup
# (./scripts/restore.sh dalil).
set -euo pipefail
# shellcheck source=SCRIPTDIR/lib.sh
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

# Defaults deploy Dalil. Another app on this server overrides them, e.g. (DEPLOYMENT.md §15):
#   APP_SERVICE=example-app APP_ENV_FILE=example-app.env APP_IMAGE_VAR=EXAMPLE_APP_IMAGE \
#   APP_DB=example_app APP_MIGRATE_SERVICE= APP_HOST=api.example-app ./scripts/deploy.sh
SERVICE="${APP_SERVICE:-dalil-api}"
APP_ENV_FILE="${APP_ENV_FILE:-dalil.env}"
IMAGE_VAR="${APP_IMAGE_VAR:-DALIL_IMAGE}"
APP_DB="${APP_DB:-dalil}"
MIGRATE_SERVICE="${APP_MIGRATE_SERVICE-migrate}" # empty = the app has no migrate step
APP_HOST_PREFIX="${APP_HOST:-api.dalil}"
HEALTH_TIMEOUT=180
STATE_PREFIX="${STATE_DIR}/${SERVICE}"

image=""
build_dir=""
mode="deploy"
skip_backup="no"
skip_migrate="no"

while [[ $# -gt 0 ]]; do
    case "$1" in
        --build) build_dir="${2:?--build needs the path to the server/ source folder}"; shift 2 ;;
        --rollback) mode="rollback"; shift ;;
        --restart) mode="restart"; shift ;;
        --infra-only) mode="infra"; shift ;;
        --skip-backup) skip_backup="yes"; shift ;;
        --skip-migrate) skip_migrate="yes"; shift ;;
        -h | --help) sed -n '2,21p' "$0"; exit 0 ;;
        -*) die "unknown option $1 (see --help)" ;;
        *) image="$1"; shift ;;
    esac
done

require_docker
require_stack_files "$APP_ENV_FILE"
mkdir -p "$STATE_DIR"
chmod 700 "$STATE_DIR"

# One deploy at a time.
exec 9>"${STATE_DIR}/deploy.lock" # one lock for the whole server
flock -n 9 || die "another deploy is running"

domain="$(env_get DOMAIN)"

# ---------------------------------------------------------------------------
start_infra() {
    info "starting infrastructure (postgres, backup, caddy)"
    dc up -d --build postgres backup caddy
    wait_postgres

    # Caddy reads its config at start; restart it when the Caddyfile changed (after validating).
    local sum_file="${STATE_DIR}/caddyfile.sha256" new_sum
    new_sum="$(sha256sum "${STACK_DIR}/Caddyfile" | cut -d' ' -f1)"
    if [[ -f "$sum_file" && "$(cat "$sum_file")" != "$new_sum" ]]; then
        info "Caddyfile changed - validating and restarting caddy"
        dc run --rm --no-deps -T caddy caddy validate --config /etc/caddy/Caddyfile --adapter caddyfile \
            || die "Caddyfile is invalid; caddy keeps running with the previous config"
        dc restart caddy
    fi
    printf '%s\n' "$new_sum" >"$sum_file"
    ok "infrastructure is up"
}

check_app_env() {
    local url
    url="$(env_get DATABASE_URL "${STACK_DIR}/${APP_ENV_FILE}")"
    [[ -n "$url" && "$url" != *REPLACE_WITH* ]] \
        || die "DATABASE_URL in ${APP_ENV_FILE} is not set - run ./scripts/create-app-db.sh ${APP_DB}"
}

running_ids() { dc ps -q "$SERVICE"; }

rollout() { # <image>
    local target="$1" old=() all=() new=() id
    export "${IMAGE_VAR}=${target}"

    # Drop stopped leftovers from an interrupted deploy.
    mapfile -t all < <(dc ps -a -q "$SERVICE")
    mapfile -t old < <(running_ids)
    for id in "${all[@]}"; do
        [[ " ${old[*]} " == *" ${id} "* ]] || docker rm -f "$id" >/dev/null
    done

    if [[ ${#old[@]} -eq 0 ]]; then
        info "starting ${SERVICE} (first start, nothing to swap)"
        dc up -d --no-deps "$SERVICE"
        mapfile -t new < <(running_ids)
        [[ ${#new[@]} -gt 0 ]] || die "${SERVICE} did not start (./scripts/logs.sh ${SERVICE})"
        if ! wait_healthy "${new[0]}" "$HEALTH_TIMEOUT"; then
            docker logs --tail 80 "${new[0]}" >&2 || true
            die "${SERVICE} is not healthy - see the log above (often a missing/invalid variable in ${APP_ENV_FILE})"
        fi
        return 0
    fi

    printf '%s\n' "$(docker inspect -f '{{.Config.Image}}' "${old[0]}")" >"${STATE_PREFIX}.previous_image.candidate"

    info "starting new ${SERVICE} next to the running one"
    dc up -d --no-deps --no-recreate --scale "${SERVICE}=$((${#old[@]} + 1))" "$SERVICE"
    mapfile -t all < <(dc ps -a -q "$SERVICE")
    for id in "${all[@]}"; do
        [[ " ${old[*]} " == *" ${id} "* ]] || new+=("$id")
    done
    [[ ${#new[@]} -eq 1 ]] || die "expected exactly one new container, found ${#new[@]}"

    info "waiting for the new container to pass /health (up to ${HEALTH_TIMEOUT}s)"
    if ! wait_healthy "${new[0]}" "$HEALTH_TIMEOUT"; then
        warn "new version is NOT healthy - rolling back (the old version never stopped serving)"
        docker logs --tail 80 "${new[0]}" >&2 || true
        docker rm -f "${new[0]}" >/dev/null
        rm -f "${STATE_PREFIX}.previous_image.candidate"
        die "deploy of ${target} failed; still running the previous version"
    fi

    # Let Caddy's DNS refresh (2 s) see the new replica before the old one goes away.
    sleep 5
    info "stopping the old container(s)"
    docker stop -t 20 "${old[@]}" >/dev/null
    docker rm "${old[@]}" >/dev/null
    mv "${STATE_PREFIX}.previous_image.candidate" "${STATE_PREFIX}.previous_image"
}

public_health_check() {
    [[ -n "$domain" ]] || return 0
    local host="${APP_HOST_PREFIX}.${domain}"
    if curl -fsS --max-time 10 --resolve "${host}:443:127.0.0.1" "https://${host}/health" >/dev/null 2>&1; then
        ok "https://${host}/health answers through Caddy"
    else
        warn "https://${host}/health is not reachable through Caddy yet (DNS / certificate still pending?)."
        warn "check: ./scripts/logs.sh caddy"
    fi
}

backup_before_migrating() {
    if [[ "$skip_backup" == "yes" ]]; then
        warn "skipping pre-deploy backup (--skip-backup)"
    elif [[ -z "$(env_get RESTIC_REPOSITORY)" ]]; then
        warn "backups are not configured (RESTIC_REPOSITORY empty) - deploying WITHOUT a pre-deploy backup"
    else
        info "pre-deploy backup of database '${APP_DB}'"
        "${SCRIPT_DIR}/backup-now.sh" "$APP_DB" || die "pre-deploy backup failed (re-run with --skip-backup to deploy anyway)"
    fi
}

# ---------------------------------------------------------------------------
start_infra
[[ "$mode" == "infra" ]] && exit 0
check_app_env

case "$mode" in
    rollback)
        [[ -f "${STATE_PREFIX}.previous_image" ]] || die "no previous image recorded yet"
        image="$(cat "${STATE_PREFIX}.previous_image")"
        skip_migrate="yes"; skip_backup="yes"
        info "rolling back to ${image}"
        ;;
    restart)
        image="${image:-$(env_get "$IMAGE_VAR")}"
        skip_migrate="yes"; skip_backup="yes"
        ;;
esac

if [[ -n "$build_dir" ]]; then
    [[ -f "${build_dir}/Dockerfile" ]] || die "${build_dir}/Dockerfile not found"
    image="${SERVICE}:build-$(date +%Y%m%d%H%M%S)"
    info "building ${image} from ${build_dir} (10-30 min on a small VPS)"
    docker build -t "$image" "$build_dir"
else
    image="${image:-$(env_get "$IMAGE_VAR")}"
    [[ -n "$image" ]] || die "no image given and ${IMAGE_VAR} is empty in .env"
    if [[ "$mode" == "deploy" || -z "$(docker image ls -q "$image")" ]]; then
        info "pulling ${image}"
        docker pull "$image" || die "cannot pull ${image} (private GHCR image? run: docker login ghcr.io)"
    fi
fi
export "${IMAGE_VAR}=${image}"

if [[ "$skip_migrate" == "no" && -n "$MIGRATE_SERVICE" ]]; then
    backup_before_migrating
    info "running database migrations"
    dc run --rm -T "$MIGRATE_SERVICE" || die "migrations failed - the running version was not touched (./scripts/logs.sh)"
fi

rollout "$image"
env_set "$IMAGE_VAR" "$image"
ok "deployed ${image}"
public_health_check
docker image prune -f >/dev/null 2>&1 || true
