#!/usr/bin/env bash
set -euo pipefail

APP_DIR="$HOME/.local/share/InventorySystem"
REPO="$APP_DIR/repo"
VENV_BIN="$APP_DIR/venv/bin"
ENV_FILE="$APP_DIR/.env"
COMPOSE_FILE="$REPO/docker-compose.yml"
LAUNCHER="$HOME/.local/bin/InventorySystem"

if [ ! -d "$REPO/.git" ]; then
    echo "Error: Repository not found. Please reinstall InventorySystem." >&2
    exit 1
fi

if [ -n "$(git -C "$REPO" status --porcelain)" ]; then
    echo "Warning: You have local changes in the repository:"
    git -C "$REPO" status -s

    read -rp "Would you like to overwrite local changes and continue? (y/N) " -n 1 -r
    echo

    if [[ ! "$REPLY" =~ ^[Yy]$ ]]; then
        echo "Update aborted."
        exit 1
    fi

    echo "Overwriting local changes..."
    git -C "$REPO" reset --hard HEAD
    git -C "$REPO" clean -fd
fi

echo "Checking for updates..."

git -C "$REPO" fetch --tags --all --prune

CURRENT_TAG=$(git -C "$REPO" describe --tags --exact-match 2>/dev/null || echo "unknown")
LATEST_TAG=$(git -C "$REPO" tag --sort=-v:refname | head -n1 || true)

if [ -n "$LATEST_TAG" ]; then

    if [ "$CURRENT_TAG" = "$LATEST_TAG" ]; then
        echo "Already running the latest release: $CURRENT_TAG"
    else
        echo "Updating $CURRENT_TAG -> $LATEST_TAG"
        git -C "$REPO" checkout "$LATEST_TAG"
    fi

else
    echo "No tags found. Falling back to main branch..."

    git -C "$REPO" checkout main
    git -C "$REPO" pull --ff-only
fi

if [ ! -f "$ENV_FILE" ]; then
    echo "Error: Database configuration file not found: $ENV_FILE" >&2
    echo "Please run the installer again." >&2
    exit 1
fi

if [ ! -f "$COMPOSE_FILE" ]; then
    echo "Error: Docker Compose file not found: $COMPOSE_FILE" >&2
    exit 1
fi

if ! command -v docker >/dev/null 2>&1; then
    echo "Error: Docker is not installed or not in PATH." >&2
    exit 1
fi

if [ ! -x "$VENV_BIN/python" ]; then
    echo "Creating virtual environment..."
    python3 -m venv "$APP_DIR/venv"
fi

echo "Updating Python dependencies..."

"$VENV_BIN/python" -m pip install --upgrade pip
"$VENV_BIN/python" -m pip install --upgrade -r "$REPO/requirements.txt"

echo "Ensuring PostgreSQL is running..."

docker compose \
    --project-directory "$REPO" \
    --env-file "$ENV_FILE" \
    -f "$COMPOSE_FILE" \
    up -d

echo "Updating launcher..."

install -m 755 "$REPO/scripts/launcher.sh" "$LAUNCHER"

echo
echo "InventorySystem is up to date."
echo "Version: $(git -C "$REPO" describe --tags --always)"