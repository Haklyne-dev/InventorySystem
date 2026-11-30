#!/usr/bin/env bash
set -euo pipefail

APP_DIR="$HOME/.local/share/InventorySystem"
REPO="$APP_DIR/repo"
VENV_BIN="$APP_DIR/venv/bin"
ENV_FILE="$APP_DIR/.env"

if [[ "${1:-}" = "--version" || "${1:-}" = "-v" ]]; then
    git -C "$REPO" describe --tags --always
    exit 0
fi

if [[ "${1:-}" = "--help" || "${1:-}" = "-h" ]]; then
    echo "Usage: InventorySystem [options]"
    echo "Options:"
    echo "  -h, --help     Display this help message"
    echo "  -v, --version  Display the current version"
    echo "  update         Update the application to the latest version"
    echo "  uninstall      Remove the application and launcher"
    exit 0
fi

if [ "${1:-}" = "update" ]; then
    exec bash "$REPO/scripts/update.sh"
fi

if [ "${1:-}" = "uninstall" ]; then
    exec bash "$REPO/scripts/uninstall.sh"
fi

if [ ! -f "$ENV_FILE" ]; then
    echo "Error: Database configuration file not found: $ENV_FILE" >&2
    exit 1
fi

if [ ! -x "$VENV_BIN/python" ]; then
    echo "Error: Python virtual environment not found. Reinstall the application." >&2
    exit 1
fi

run_app() {
    cd "$REPO/src"

    INVENTORY_HOME="$APP_DIR" "$VENV_BIN/python" -c '
import os
import runpy
import sys
from dotenv import load_dotenv

load_dotenv(os.path.join(os.environ["INVENTORY_HOME"], ".env"))

sys.argv = ["main.py"] + sys.argv[2:]
runpy.run_path("main.py", run_name="__main__")
' "$REPO/src/main.py" "$@"
}

if run_app "$@"; then
    exit 0
else
    status=$?
fi

if [ "$status" -eq 42 ]; then
    echo "Server requested an update, updating now..."

    bash "$REPO/scripts/update.sh"

    if run_app "$@"; then
        exit 0
    else
        exit $?
    fi
fi

exit "$status"