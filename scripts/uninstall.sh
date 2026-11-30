#!/usr/bin/env bash
set -euo pipefail

APP_DIR="$HOME/.local/share/InventorySystem"
REPO="$APP_DIR/repo"
BIN_DIR="$HOME/.local/bin"
LAUNCHER="$BIN_DIR/InventorySystem"
ENV_FILE="$APP_DIR/.env"
COMPOSE_FILE="$REPO/docker-compose.yml"

echo "Warning: This will uninstall InventorySystem application files."
echo "The PostgreSQL database volume and database configuration will be preserved."
echo

read -rp "Do you want to proceed? (y/N): " REPLY

if [[ ! "$REPLY" =~ ^[Yy]$ ]]; then
    echo "Aborted."
    exit 1
fi

if [ -f "$COMPOSE_FILE" ] && [ -f "$ENV_FILE" ]; then
    if ! command -v docker >/dev/null 2>&1; then
        echo "Error: Docker is required to stop the database container." >&2
        echo "Uninstall cancelled. No files were removed."
        exit 1
    fi

    echo "Stopping PostgreSQL..."

    docker compose \
        --project-directory "$REPO" \
        --env-file "$ENV_FILE" \
        -f "$COMPOSE_FILE" \
        down

elif [ -d "$REPO" ]; then
    echo "Warning: Could not find the Docker Compose file or .env."
    echo "Cannot safely stop the database. Uninstall cancelled."
    exit 1
fi

echo "Removing application files..."

rm -rf "$REPO"
rm -rf "$APP_DIR/venv"
rm -f "$LAUNCHER"

echo
echo "Finished uninstalling InventorySystem."
echo "Database volume and configuration preserved."
echo "Configuration: $ENV_FILE"