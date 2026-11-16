#!/bin/sh
# Auto-deploy for the Maya Live LiveKit server.
#
# Run by the livekit-autodeploy systemd timer (every 2 minutes, as root).
# When origin/main has new commits it fast-forwards this checkout and runs
# `docker compose up -d --build`, which rebuilds the image from cache and
# recreates only the services whose config or image changed.
#
# A recreate of the livekit service drops lives running at that moment for a
# few seconds (the app reconnects by itself). Pushes that touch only docs do
# not trigger a deploy.
#
# Install (as root, from the repo folder): sh deploy/install-autodeploy.sh
set -eu

# Defaults come from where this script lives, so the same file works for any
# server user (e.g. /home/streamingengine/apps/streamingengine).
SCRIPT_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
APP_DIR=${APP_DIR:-$(dirname -- "$SCRIPT_DIR")}
APP_USER=${APP_USER:-$(stat -c %U "$APP_DIR")}
BRANCH=${BRANCH:-main}
LOCK=/run/livekit-autodeploy.lock

cd "$APP_DIR"
exec 9>"$LOCK"
flock -n 9 || exit 0

as_app() { sudo -u "$APP_USER" "$@"; }

as_app git fetch --quiet origin "$BRANCH"
LOCAL=$(as_app git rev-parse HEAD)
REMOTE=$(as_app git rev-parse "origin/$BRANCH")
[ "$LOCAL" = "$REMOTE" ] && exit 0

# Only deploy for changes that affect the running server.
if ! as_app git diff --name-only "$LOCAL" "$REMOTE" |
  grep -qvE '^(docs/|deploy/README\.md$|.*\.md$|\.github/)'; then
  as_app git merge --ff-only --quiet "origin/$BRANCH"
  echo "autodeploy: $LOCAL -> $REMOTE (docs only, no restart)"
  exit 0
fi

# Never lose a hand edit on the server: keep it in a stash.
if ! as_app git diff --quiet || ! as_app git diff --cached --quiet; then
  as_app git stash push --quiet -m "autodeploy $(date -u +%Y%m%dT%H%M%SZ)"
  echo "autodeploy: local changes stashed (git stash list)"
fi

as_app git merge --ff-only --quiet "origin/$BRANCH"
echo "autodeploy: $LOCAL -> $REMOTE, deploying"

DOCKER_BUILDKIT=1 docker compose up -d --build --remove-orphans
docker image prune -f >/dev/null 2>&1 || true
echo "autodeploy: done"
