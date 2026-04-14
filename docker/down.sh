#!/usr/bin/env bash

set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(cd "$ROOT_DIR/.." && pwd)"
COMPOSE_FILE="$ROOT_DIR/docker-compose.yml"
CONFIG_FILE="$PROJECT_ROOT/.project.env"
PURGE=false

log() {
    printf '\n[%s] %s\n' "$(date '+%H:%M:%S')" "$1"
}

fail() {
    echo "$1" >&2
    exit 1
}

load_config() {
    [[ -f "$CONFIG_FILE" ]] || fail "Missing $CONFIG_FILE"
    set -a
    # shellcheck disable=SC1090
    source "$CONFIG_FILE"
    set +a
    : "${PROJECT_NAME:?Missing PROJECT_NAME in .project.env}"
}

compose() {
    docker compose \
        --project-name "$PROJECT_NAME" \
        --env-file "$CONFIG_FILE" \
        -f "$COMPOSE_FILE" "$@"
}

if [[ "${1:-}" == "--purge" ]]; then
    PURGE=true
fi

load_config

log "Stopping development environment"
if [[ "$PURGE" == "true" ]]; then
    log "Removing containers and PostgreSQL volume"
    compose down --volumes --remove-orphans
else
    compose down --remove-orphans
fi

log "Environment stopped"
