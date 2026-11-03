#!/usr/bin/env bash
# Create (idempotently) a database + login role for one app in the shared Postgres, and print the
# DATABASE_URL to paste into that app's env file.
#
#   ./scripts/create-app-db.sh dalil                    # first time: creates role + database
#   ./scripts/create-app-db.sh dalil --reset-password   # new password for an existing role
#
# Each app owns only its own database; other apps' roles cannot even connect to it.
set -euo pipefail
# shellcheck source=SCRIPTDIR/lib.sh
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

usage() { echo "usage: $0 <name> [--reset-password]   (name: lowercase letters, digits, _)" >&2; exit 2; }

name="${1:-}"
reset="no"
[[ "${2:-}" == "--reset-password" ]] && reset="yes"
[[ "$name" =~ ^[a-z][a-z0-9_]{1,30}$ ]] || usage
[[ "$name" != "postgres" ]] || die "'postgres' is reserved"

require_docker
require_stack_files
dc up -d postgres >/dev/null
wait_postgres

role_exists="$(psql_super -At -c "SELECT 1 FROM pg_roles WHERE rolname = '${name}'")"
password=""
if [[ "$role_exists" != "1" || "$reset" == "yes" ]]; then
    password="$(openssl rand -hex 24)"
fi

# Values go through stdin (not the command line) so the password never appears in `ps`.
{
    printf '\\set name %s\n' "$name"
    if [[ -n "$password" ]]; then printf '\\set pw %s\n' "$password"; fi
    cat <<'SQL'
SELECT format('CREATE ROLE %I LOGIN', :'name')
WHERE NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = :'name') \gexec
\if :{?pw}
SELECT format('ALTER ROLE %I WITH LOGIN PASSWORD %L', :'name', :'pw') \gexec
\endif
SELECT format('CREATE DATABASE %I OWNER %I', :'name', :'name')
WHERE NOT EXISTS (SELECT 1 FROM pg_database WHERE datname = :'name') \gexec
SELECT format('REVOKE ALL ON DATABASE %I FROM PUBLIC', :'name') \gexec
SELECT format('GRANT CONNECT, TEMPORARY ON DATABASE %I TO %I', :'name', :'name') \gexec
SQL
} | psql_super

ok "database '${name}' and role '${name}' are ready"
if [[ -n "$password" ]]; then
    echo
    echo "Put this line in ${STACK_DIR}/${name}.env (it is shown only once):"
    echo
    echo "DATABASE_URL=postgres://${name}:${password}@postgres:5432/${name}?tlsmode=disable"
    echo
    [[ "$reset" == "yes" ]] && warn "password changed: update ${name}.env and restart the app (./scripts/deploy.sh --restart)"
else
    info "role already existed; password unchanged (use --reset-password to issue a new one)"
fi
