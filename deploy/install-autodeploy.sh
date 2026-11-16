#!/bin/sh
# Installs (or re-installs) the LiveKit auto-deploy systemd timer for THIS
# checkout. Run as root from anywhere:
#   sudo sh /home/<user>/apps/streamingengine/deploy/install-autodeploy.sh
# Uninstall: sudo sh .../install-autodeploy.sh uninstall
set -eu

SCRIPT_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
APP_DIR=$(dirname -- "$SCRIPT_DIR")
APP_USER=$(stat -c %U "$APP_DIR")
UNIT=/etc/systemd/system/livekit-autodeploy

if [ "$(id -u)" != 0 ]; then echo "run as root (sudo)"; exit 1; fi

if [ "${1:-}" = uninstall ]; then
  systemctl disable --now livekit-autodeploy.timer 2>/dev/null || true
  rm -f "$UNIT.service" "$UNIT.timer"
  systemctl daemon-reload
  echo "auto-deploy removed"; exit 0
fi

[ -f "$APP_DIR/.env" ] || { echo "missing $APP_DIR/.env (copy .env.example first)"; exit 1; }
command -v flock >/dev/null || { echo "flock missing: apt install util-linux"; exit 1; }
sudo -u "$APP_USER" git -C "$APP_DIR" fetch --quiet origin main ||
  { echo "user $APP_USER cannot git fetch (check its GitHub deploy key)"; exit 1; }

cat > "$UNIT.service" <<UNITEOF
[Unit]
Description=LiveKit auto-deploy for $APP_DIR (pull main, docker compose up)
After=network-online.target docker.service
Wants=network-online.target

[Service]
Type=oneshot
Environment=APP_DIR=$APP_DIR APP_USER=$APP_USER
ExecStart=/bin/sh $APP_DIR/deploy/autodeploy.sh
TimeoutStartSec=1800
UNITEOF
cp "$SCRIPT_DIR/livekit-autodeploy.timer" "$UNIT.timer"

systemctl daemon-reload
systemctl enable --now livekit-autodeploy.timer
systemctl start livekit-autodeploy.service
echo "auto-deploy installed for $APP_DIR (user $APP_USER), checks every 2 minutes"
echo "logs: journalctl -u livekit-autodeploy -n 30 --no-pager"
