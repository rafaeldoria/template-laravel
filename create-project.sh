#!/usr/bin/env bash

set -euo pipefail

BASE_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECTS_DIR="$(cd "$BASE_DIR/.." && pwd)"
TEMPLATE_DOCKER_DIR="$BASE_DIR/docker"
TEMPLATE_SCAFFOLD_DIR="$BASE_DIR/scaffold/project-root"
PROJECT_NAME="${1:-}"
APP_PORT_INPUT="${2:-}"
DB_PORT_INPUT="${3:-}"

usage() {
    echo "Usage: $(basename "$0") <project-name> [app-port] [db-port]"
}

fail() {
    echo "$1" >&2
    exit 1
}

slugify() {
    printf '%s' "$1" | tr '[:upper:]' '[:lower:]' | sed -E 's/[^a-z0-9]+/-/g; s/^-+//; s/-+$//; s/-+/-/g'
}

next_port() {
    local start="$1"
    local key="$2"
    local port="$start"

    while grep -Rhs "^${key}=${port}$" "$PROJECTS_DIR"/*/.project.env 2>/dev/null >/dev/null; do
        port=$((port + 1))
    done

    printf '%s' "$port"
}

[[ -n "$PROJECT_NAME" ]] || { usage; exit 1; }

PROJECT_SLUG="$(slugify "$PROJECT_NAME")"
[[ -n "$PROJECT_SLUG" ]] || fail "Invalid project name: $PROJECT_NAME"
TARGET_DIR="$PROJECTS_DIR/$PROJECT_SLUG"
[[ ! -e "$TARGET_DIR" ]] || fail "Target already exists: $TARGET_DIR"

APP_PORT="${APP_PORT_INPUT:-$(next_port 8080 APP_PORT)}"
VITE_PORT="$(next_port 5173 VITE_PORT)"
DB_PORT="${DB_PORT_INPUT:-$(next_port 5432 DB_PORT)}"

mkdir -p "$TARGET_DIR/docker" "$TARGET_DIR/src"
cp -R "$TEMPLATE_DOCKER_DIR/." "$TARGET_DIR/docker/"

if [[ -d "$TEMPLATE_SCAFFOLD_DIR" ]]; then
    cp -R "$TEMPLATE_SCAFFOLD_DIR/." "$TARGET_DIR/"
fi

cat > "$TARGET_DIR/.project.env" <<ENVEOF
PROJECT_NAME=$PROJECT_SLUG
APP_PORT=$APP_PORT
VITE_PORT=$VITE_PORT
DB_PORT=$DB_PORT
DB_DATABASE=app
DB_USERNAME=app
DB_PASSWORD=app
ENVEOF

chmod +x "$TARGET_DIR/docker/up.sh" "$TARGET_DIR/docker/down.sh"

echo "Project created: $TARGET_DIR"
echo "Application port: $APP_PORT"
echo "Vite port: $VITE_PORT"
echo "Database port: $DB_PORT"
echo "Next step: cd $TARGET_DIR/docker && ./up.sh"
