#!/usr/bin/env bash
set -euo pipefail

REPO_URL="https://github.com/Haklyne-dev/InventorySystem.git"
APP_DIR="$HOME/.local/share/InventorySystem"
REPO="$APP_DIR/repo"
BIN_DIR="$HOME/.local/bin"
LAUNCHER="$BIN_DIR/InventorySystem"
ENV_FILE="$APP_DIR/.env"
COMPOSE_FILE="$REPO/docker-compose.yml"

echo "Installing to: $APP_DIR"

mkdir -p "$APP_DIR" "$BIN_DIR"

echo "Fetching latest version..."

if [ -d "$REPO/.git" ]; then
    git -C "$REPO" fetch --tags --all
else
    git clone "$REPO_URL" "$REPO"
    git -C "$REPO" fetch --tags --all
fi

LATEST_TAG=$(git -C "$REPO" tag --sort=-v:refname | head -n1 || true)

if [ -n "$LATEST_TAG" ]; then
    echo "Checking out release: $LATEST_TAG"
    git -C "$REPO" checkout "$LATEST_TAG"
else
    echo "No tags found. Using main branch..."
    git -C "$REPO" checkout main
    git -C "$REPO" pull --ff-only
fi

touch "$ENV_FILE"
chmod 600 "$ENV_FILE"

ensure_env_default() {
    local key="$1"
    local value="$2"

    if ! grep -Eq "^[[:space:]]*${key}[[:space:]]*=" "$ENV_FILE"; then
        printf '%s=%s\n' "$key" "$value" >> "$ENV_FILE"
    fi
}

ensure_env_default "POSTGRES_USER" "user"
ensure_env_default "POSTGRES_HOST" "localhost"
ensure_env_default "POSTGRES_PORT" "5432"
ensure_env_default "POSTGRES_DB" "robotics_db"

EXISTING_PASSWORD=$(awk -F= '
    /^[[:space:]]*POSTGRES_PASSWORD[[:space:]]*=/ {
        sub(/^[^=]*=/, "")
        gsub(/^[[:space:]]+|[[:space:]]+$/, "")
        print
        exit
    }
' "$ENV_FILE")

if [ -z "$EXISTING_PASSWORD" ] ||
   [ "$EXISTING_PASSWORD" = "''" ] ||
   [ "$EXISTING_PASSWORD" = '""' ]; then

    echo
    echo "PostgreSQL requires a database password."

    read -rsp "Enter PostgreSQL password: " PASSWORD
    echo
    read -rsp "Confirm PostgreSQL password: " CONFIRM_PASSWORD
    echo

    if [ -z "$PASSWORD" ]; then
        echo "Error: Password cannot be empty." >&2
        exit 1
    fi

    if [ "$PASSWORD" != "$CONFIRM_PASSWORD" ]; then
        echo "Error: Passwords do not match." >&2
        exit 1
    fi

    # Escape characters for dotenv and Docker Compose.
    ESCAPED_PASSWORD=${PASSWORD//\\/\\\\}
    ESCAPED_PASSWORD=${ESCAPED_PASSWORD//\'/\\\'}

    # Replace any existing empty password entry.
    TEMP_ENV="$ENV_FILE.tmp"
    awk '!/^[[:space:]]*POSTGRES_PASSWORD[[:space:]]*=/' \
        "$ENV_FILE" > "$TEMP_ENV"
    mv "$TEMP_ENV" "$ENV_FILE"

    printf "POSTGRES_PASSWORD='%s'\n" "$ESCAPED_PASSWORD" >> "$ENV_FILE"
    chmod 600 "$ENV_FILE"

    unset PASSWORD CONFIRM_PASSWORD ESCAPED_PASSWORD

    echo "Password verified successfully."
else
    echo "Existing PostgreSQL password found. Reusing it."
fi

if [ ! -f "$COMPOSE_FILE" ]; then
    echo "Error: Docker Compose file not found: $COMPOSE_FILE" >&2
    exit 1
fi

if ! command -v docker >/dev/null 2>&1; then
    echo "Error: Docker is not installed or not in PATH." >&2
    exit 1
fi

echo "Checking Docker..."

docker info >/dev/null
docker compose version >/dev/null

echo "Starting PostgreSQL..."

docker compose \
    --project-directory "$REPO" \
    --env-file "$ENV_FILE" \
    -f "$COMPOSE_FILE" \
    up -d

echo "Setting up virtual environment..."

python3 -m venv "$APP_DIR/venv"
VENV_BIN="$APP_DIR/venv/bin"

"$VENV_BIN/python" -m pip install --upgrade pip
"$VENV_BIN/python" -m pip install -r "$REPO/requirements.txt"

echo "Creating launcher script..."

install -m 755 "$REPO/scripts/launcher.sh" "$LAUNCHER"

echo "Installed InventorySystem ${LATEST_TAG:-main}"

mkdir -p "$BIN_DIR"

if [ -f "$HOME/.bashrc" ] &&
   ! grep -Fq 'export PATH="$HOME/.local/bin:$PATH"' "$HOME/.bashrc"; then
    echo 'export PATH="$HOME/.local/bin:$PATH"' >> "$HOME/.bashrc"
    echo "Added ~/.local/bin to PATH in .bashrc."
fi

if [ -f "$HOME/.zshrc" ] &&
   ! grep -Fq 'export PATH="$HOME/.local/bin:$PATH"' "$HOME/.zshrc"; then
    echo 'export PATH="$HOME/.local/bin:$PATH"' >> "$HOME/.zshrc"
    echo "Added ~/.local/bin to PATH in .zshrc."
fi

echo
echo "Installation complete!"
echo "Start the server by running 'InventorySystem'."
echo "You may need to restart your terminal or reload your shell configuration."