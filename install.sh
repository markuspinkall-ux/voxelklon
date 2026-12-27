#!/bin/sh
# Hijacked Ship: Spielserver als Dienst auf Fedora einrichten, ohne Gibeon Server Center.
# Auf Gibeon OS Server stattdessen den Shop benutzen, siehe README.md.
# Aufruf: sudo sh install.sh
set -e
PORT="${PORT:-24680}"
REPO="${GITHUB_REPO:-markuspinkall-ux/voxelklon}"
ZIEL="${ZIEL:-/var/lib/destroy-all}"
[ "$(id -u)" -eq 0 ] || { echo "Bitte mit sudo starten: sudo sh install.sh"; exit 1; }
command -v node >/dev/null 2>&1 || dnf install -y nodejs
[ "$(node -p 'process.versions.node.split(".")[0]')" -ge 18 ] || { echo "Node.js 18 oder neuer wird gebraucht."; exit 1; }
id destroy-all >/dev/null 2>&1 || useradd --system --home-dir "$ZIEL" --shell /usr/sbin/nologin destroy-all
mkdir -p "$ZIEL"
HIER="$(cd "$(dirname "$0")" && pwd)"
for f in server.js index.html start.sh install.sh; do
  if [ -f "$HIER/$f" ]; then [ "$HIER" = "$ZIEL" ] || cp "$HIER/$f" "$ZIEL/$f"
  else curl -fsSL "https://raw.githubusercontent.com/$REPO/main/$f" -o "$ZIEL/$f"; fi
done
chown -R destroy-all: "$ZIEL"
cat > /etc/systemd/system/destroy-all.service <<DIENST
[Unit]
Description=Hijacked Ship Spielserver
After=network-online.target
Wants=network-online.target

[Service]
User=destroy-all
WorkingDirectory=$ZIEL
Environment=PORT=$PORT GITHUB_REPO=$REPO
ExecStart=$(command -v node) server.js
Restart=always
RestartSec=2
NoNewPrivileges=yes
ProtectSystem=strict
ProtectHome=yes
PrivateTmp=yes
ReadWritePaths=$ZIEL

[Install]
WantedBy=multi-user.target
DIENST
systemctl daemon-reload
systemctl enable destroy-all
systemctl restart destroy-all
if command -v firewall-cmd >/dev/null 2>&1 && firewall-cmd --state >/dev/null 2>&1; then
  firewall-cmd --permanent --add-port="$PORT/udp" --add-port="$PORT/tcp"
  firewall-cmd --reload
fi
echo "Fertig. Statusseite: http://$(hostname):$PORT  Einstellungen: $ZIEL/data/server.cfg"
echo "Für Spieler von aussen im Router Port $PORT (UDP) auf diesen Rechner weiterleiten."
