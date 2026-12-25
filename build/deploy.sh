#!/bin/bash
set -euo pipefail

# Usage: npm run deploy:prod   (builds the frontend, then runs this script)
# Deploys the Strapi backend and the Angular frontend to a single server.
#
# Server settings come from deploy/deploy.env (gitignored; copy
# deploy/deploy.env.example). Variables already set in the environment win
# over the file.
#
# Recommended flow: run with DEPLOY_DRY_RUN=1 first and inspect the itemized
# rsync lists, then run for real.
#
# Variables:
#   DEPLOY_HOST                  target host (required; no local mode)
#   DEPLOY_USER                  ssh user (required)
#   DEPLOY_BACKEND_DIR           backend directory on the server (required)
#   DEPLOY_WEB_DIR               frontend web root on the server (required)
#   DEPLOY_PM2_NAME              pm2 process running the backend (required unless
#                                DEPLOY_RELOAD_CMD or DEPLOY_NO_RELOAD=1 is set)
#   DEPLOY_ENV                   production (default)
#   DEPLOY_PARTS                 what to deploy: "backend frontend" (default), or just one
#   DEPLOY_DRY_RUN=1             rsync -n only: no npm ci, no build, no restart
#   DEPLOY_DELETE=1              add --delete to the backend sync; excluded paths
#                                (.env, node_modules, public/uploads, ...) survive
#   DEPLOY_FORCE_BUILD=1         rebuild the backend even when no files changed
#   DEPLOY_NO_RELOAD=1           skip the pm2 restart
#   DEPLOY_RELOAD_CMD            reload command (default: pm2 restart $DEPLOY_PM2_NAME)
#   DEPLOY_SSH                   ssh command (default: ssh; ~/.ssh/config supplies port/key)
#
# The frontend web root is replaced exactly (rsync --delete). The backend is
# synced from source and rebuilt on the server with `npm run build`; `npm ci`
# runs only when package files changed.

cd "$(dirname "$0")/.."

CONFIG_FILE="deploy/deploy.env"
if [[ -f "$CONFIG_FILE" ]]; then
  while IFS='=' read -r key value; do
    if [[ -z "${!key:-}" ]]; then
      export "$key=$value"
    fi
  done < <(grep -E '^DEPLOY_[A-Z0-9_]+=' "$CONFIG_FILE")
fi

DEPLOY_HOST="${DEPLOY_HOST:-}"
DEPLOY_USER="${DEPLOY_USER:-}"
DEPLOY_BACKEND_DIR="${DEPLOY_BACKEND_DIR:-}"
DEPLOY_WEB_DIR="${DEPLOY_WEB_DIR:-}"
DEPLOY_PM2_NAME="${DEPLOY_PM2_NAME:-}"
DEPLOY_ENV="${DEPLOY_ENV:-production}"
DEPLOY_PARTS="${DEPLOY_PARTS:-backend frontend}"
DEPLOY_DRY_RUN="${DEPLOY_DRY_RUN:-0}"
DEPLOY_DELETE="${DEPLOY_DELETE:-0}"
DEPLOY_FORCE_BUILD="${DEPLOY_FORCE_BUILD:-0}"
DEPLOY_NO_RELOAD="${DEPLOY_NO_RELOAD:-0}"
DEPLOY_SSH="${DEPLOY_SSH:-ssh}"
FRONTEND_SOURCE="frontend/dist/my-media-manager"
EXCLUDE_FILE="build/deploy-exclude.txt"

if [[ -z "$DEPLOY_HOST" || -z "$DEPLOY_USER" || -z "$DEPLOY_BACKEND_DIR" || -z "$DEPLOY_WEB_DIR" ]]; then
  echo "Missing server settings: set DEPLOY_HOST, DEPLOY_USER, DEPLOY_BACKEND_DIR and DEPLOY_WEB_DIR" >&2
  echo "in $CONFIG_FILE (copy deploy/deploy.env.example) or in the environment." >&2
  echo "Add DEPLOY_DRY_RUN=1 to preview the rsync itemized lists first." >&2
  exit 2
fi

if [[ "$DEPLOY_ENV" != "production" ]]; then
  echo "Unknown DEPLOY_ENV: $DEPLOY_ENV (expected production)"
  exit 1
fi

if [[ -z "${DEPLOY_RELOAD_CMD:-}" && -z "$DEPLOY_PM2_NAME" && "$DEPLOY_NO_RELOAD" != "1" ]]; then
  echo "Set DEPLOY_PM2_NAME (or DEPLOY_RELOAD_CMD, or DEPLOY_NO_RELOAD=1)" >&2
  exit 2
fi
DEPLOY_RELOAD_CMD="${DEPLOY_RELOAD_CMD:-pm2 restart $DEPLOY_PM2_NAME}"

DO_BACKEND=0
DO_FRONTEND=0
for part in $DEPLOY_PARTS; do
  case "$part" in
    backend) DO_BACKEND=1 ;;
    frontend) DO_FRONTEND=1 ;;
    *) echo "Unknown DEPLOY_PARTS entry: $part (expected backend and/or frontend)"; exit 1 ;;
  esac
done

for dir in "$DEPLOY_BACKEND_DIR" "$DEPLOY_WEB_DIR"; do
  if [[ -z "$dir" ]] || [[ "$dir" == "/" ]]; then
    echo "Refusing to deploy to empty or root directory"
    exit 1
  fi
done

if [[ "$DO_BACKEND" == "1" && ! -f "$EXCLUDE_FILE" ]]; then
  echo "Exclude file not found: $EXCLUDE_FILE"
  exit 1
fi

if [[ "$DO_FRONTEND" == "1" && ! -f "$FRONTEND_SOURCE/index.html" ]]; then
  echo "Build output not found: $FRONTEND_SOURCE"
  echo "Run a build first (e.g. npm run build:frontend)"
  exit 1
fi

TARGET="$DEPLOY_USER@$DEPLOY_HOST"
RSYNC_OPTS=(-rlptD --itemize-changes --human-readable -e "$DEPLOY_SSH")
if [[ "$DEPLOY_DRY_RUN" == "1" ]]; then
  RSYNC_OPTS+=(-n)
  echo "DRY RUN: no files will be changed, no npm ci, no build, no restart."
fi

remote() {
  $DEPLOY_SSH "$TARGET" "$1"
}

if [[ "$DO_BACKEND" == "1" ]]; then
  echo "== Backend -> $TARGET:$DEPLOY_BACKEND_DIR"
  BACKEND_OPTS=("${RSYNC_OPTS[@]}" "--exclude-from=$EXCLUDE_FILE")
  if [[ "$DEPLOY_DELETE" == "1" ]]; then
    BACKEND_OPTS+=(--delete)
  fi
  ITEMIZED="$(mktemp)"
  trap 'rm -f "$ITEMIZED"' EXIT
  rsync "${BACKEND_OPTS[@]}" backend/ "$TARGET:$DEPLOY_BACKEND_DIR/" > "$ITEMIZED"
  cat "$ITEMIZED"

  if [[ "$DEPLOY_DRY_RUN" != "1" ]]; then
    if grep -qE ' package(-lock)?\.json$' "$ITEMIZED"; then
      echo "Package files changed: running npm ci"
      remote "cd '$DEPLOY_BACKEND_DIR' && npm ci"
    fi
    if [[ -s "$ITEMIZED" || "$DEPLOY_FORCE_BUILD" == "1" ]]; then
      echo "Building backend"
      remote "cd '$DEPLOY_BACKEND_DIR' && npm run build"
      if [[ "$DEPLOY_NO_RELOAD" != "1" ]]; then
        remote "cd '$DEPLOY_BACKEND_DIR' && $DEPLOY_RELOAD_CMD"
      fi
    else
      echo "Backend unchanged: skipping build and restart (DEPLOY_FORCE_BUILD=1 to override)"
    fi
    echo "Deployed backend to $TARGET:$DEPLOY_BACKEND_DIR"
  fi
fi

if [[ "$DO_FRONTEND" == "1" ]]; then
  echo "== Frontend -> $TARGET:$DEPLOY_WEB_DIR"
  rsync "${RSYNC_OPTS[@]}" --delete --omit-dir-times "$FRONTEND_SOURCE/" "$TARGET:$DEPLOY_WEB_DIR/"
  if [[ "$DEPLOY_DRY_RUN" != "1" ]]; then
    echo "Deployed frontend to $TARGET:$DEPLOY_WEB_DIR"
  fi
fi

if [[ "$DEPLOY_DRY_RUN" == "1" ]]; then
  echo "Dry run complete."
fi
