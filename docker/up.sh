#!/usr/bin/env bash

set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(cd "$ROOT_DIR/.." && pwd)"
SRC_DIR="$PROJECT_ROOT/src"
COMPOSE_FILE="$ROOT_DIR/docker-compose.yml"
CONFIG_FILE="$PROJECT_ROOT/.project.env"

log() {
    printf '\n[%s] %s\n' "$(date '+%H:%M:%S')" "$1"
}

fail() {
    echo "$1" >&2
    exit 1
}

load_config() {
    [[ -f "$CONFIG_FILE" ]] || fail "Missing $CONFIG_FILE. Create the project with template-laravel/create-project.sh."
    set -a
    # shellcheck disable=SC1090
    source "$CONFIG_FILE"
    set +a

    : "${PROJECT_NAME:?Missing PROJECT_NAME in .project.env}"
    : "${APP_PORT:?Missing APP_PORT in .project.env}"
    : "${DB_PORT:?Missing DB_PORT in .project.env}"
    : "${DB_DATABASE:?Missing DB_DATABASE in .project.env}"
    : "${DB_USERNAME:?Missing DB_USERNAME in .project.env}"
    : "${DB_PASSWORD:?Missing DB_PASSWORD in .project.env}"

    APP_URL="http://localhost:${APP_PORT}"
}

compose() {
    docker compose \
        --project-name "$PROJECT_NAME" \
        --env-file "$CONFIG_FILE" \
        -f "$COMPOSE_FILE" "$@"
}

ensure_requirements() {
    command -v docker >/dev/null 2>&1 || fail "docker not found"
    docker compose version >/dev/null 2>&1 || fail "docker compose not found"
}

ensure_directories() {
    mkdir -p "$SRC_DIR"
}

wait_for_db() {
    log "Waiting for PostgreSQL to become healthy"
    local retries=60
    local status=""
    local container_id=""

    while (( retries > 0 )); do
        container_id="$(compose ps -q db 2>/dev/null || true)"
        if [[ -n "$container_id" ]]; then
            status="$(docker inspect --format '{{if .State.Health}}{{.State.Health.Status}}{{end}}' "$container_id" 2>/dev/null || true)"
        fi

        if [[ "$status" == "healthy" ]]; then
            log "PostgreSQL is healthy"
            return 0
        fi

        sleep 2
        ((retries--))
    done

    echo "PostgreSQL did not become healthy in time"
    compose logs db || true
    exit 1
}

create_laravel_if_needed() {
    if [[ -f "$SRC_DIR/artisan" ]]; then
        log "Existing Laravel project found in src/"
        return 0
    fi

    # Docker creates this mount point when the app service starts. It is safe to
    # keep it while bootstrapping, but any other file indicates a real project
    # (or a partial/failed installation) that we must not overwrite.
    if [[ -n "$(find "$SRC_DIR" -mindepth 1 -maxdepth 1 ! -name node_modules -print -quit 2>/dev/null)" ]]; then
        fail "src/ is not empty and no Laravel project was detected."
    fi

    log "Creating a fresh Laravel 13 project"
    # Create outside /var/www/html because that directory contains the mounted
    # node_modules volume and Composer requires an empty destination.
    compose run --rm --no-deps \
        --user "$(id -u):$(id -g)" \
        --env HOME=/tmp \
        --env COMPOSER_HOME=/tmp/composer \
        app sh -lc \
        'composer create-project laravel/laravel /tmp/laravel "^13.0" && cp -a /tmp/laravel/. /var/www/html/'
}

php_env_set() {
    local key="$1"
    local value="$2"
    local escaped

    escaped=$(printf '%s' "$value" | sed 's/[\/&]/\\&/g')

    if grep -q "^${key}=" "$SRC_DIR/.env"; then
        sed -i "s/^${key}=.*/${key}=${escaped}/" "$SRC_DIR/.env"
    else
        printf '\n%s=%s\n' "$key" "$value" >> "$SRC_DIR/.env"
    fi
}

ensure_env() {
    if [[ ! -f "$SRC_DIR/.env" && -f "$SRC_DIR/.env.example" ]]; then
        log "Creating .env from .env.example"
        cp "$SRC_DIR/.env.example" "$SRC_DIR/.env"
    fi

    [[ -f "$SRC_DIR/.env" ]] || fail ".env and .env.example not found in src/"

    log "Applying local Laravel defaults"
    php_env_set APP_ENV local
    php_env_set APP_DEBUG true
    php_env_set APP_URL "$APP_URL"
    php_env_set DB_CONNECTION pgsql
    php_env_set DB_HOST db
    php_env_set DB_PORT 5432
    php_env_set DB_DATABASE "$DB_DATABASE"
    php_env_set DB_USERNAME "$DB_USERNAME"
    php_env_set DB_PASSWORD "$DB_PASSWORD"
    php_env_set SESSION_DRIVER file
    php_env_set CACHE_STORE file
    php_env_set QUEUE_CONNECTION database
}

prepare_permissions() {
    log "Preparing writable Laravel directories"
    mkdir -p \
        "$SRC_DIR/storage/app" \
        "$SRC_DIR/storage/framework/cache" \
        "$SRC_DIR/storage/framework/sessions" \
        "$SRC_DIR/storage/framework/views" \
        "$SRC_DIR/storage/logs" \
        "$SRC_DIR/bootstrap/cache"

    compose exec -u root -T app chmod -R 0777 /var/www/html/storage /var/www/html/bootstrap/cache || true
}

build_app_image() {
    log "Building application image"
    compose build app
}

start_services() {
    log "Starting database"
    compose up -d db
    wait_for_db

    log "Starting PHP and Nginx"
    compose up -d app web
}

run_laravel_setup() {
    if grep -qE '^APP_KEY=.+$' "$SRC_DIR/.env"; then
        log "Application key already exists"
    else
        log "Generating application key"
        compose exec -T app php artisan key:generate --force
    fi

    log "Running database migrations"
    compose exec -T app php artisan migrate --force

    if [[ ! -L "$SRC_DIR/public/storage" ]]; then
        log "Creating storage symlink"
        compose exec -T app php artisan storage:link || true
    fi
}

main() {
    load_config
    ensure_requirements
    ensure_directories
    build_app_image
    create_laravel_if_needed
    ensure_env
    start_services
    prepare_permissions
    run_laravel_setup

    log "Environment ready"
    echo "Project: $PROJECT_NAME"
    echo "Application: $APP_URL"
    echo "PostgreSQL: localhost:${DB_PORT} (database=${DB_DATABASE}, user=${DB_USERNAME})"
}

main "$@"
