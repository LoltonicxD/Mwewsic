#!/usr/bin/env bash
# Installe (ou met à jour) le serveur Mwewsic sur un Raspberry Pi (Raspberry Pi OS).
#
# Usage, depuis le dossier server/ :
#   sudo ./deploy/install.sh                      # musique dans ~/Musique de ton utilisateur
#   sudo ./deploy/install.sh /media/usb/Musique   # ou un autre dossier
#
# Variables optionnelles : MWEWSIC_PORT (8080 par défaut).
set -euo pipefail

if [ "$(id -u)" -ne 0 ]; then
  echo "Lance ce script avec sudo : sudo ./deploy/install.sh" >&2
  exit 1
fi

RUN_USER="${SUDO_USER:-$(logname 2>/dev/null || echo root)}"
RUN_HOME="$(getent passwd "$RUN_USER" | cut -d: -f6)"
MUSIC_DIR="${1:-$RUN_HOME/Musique}"
PORT="${MWEWSIC_PORT:-8080}"
INSTALL_DIR=/opt/mwewsic
SRC_DIR="$(cd "$(dirname "$0")/.." && pwd)"

echo "==> Utilisateur : $RUN_USER"
echo "==> Dossier de musique : $MUSIC_DIR"
echo "==> Port : $PORT"

apt-get update
apt-get install -y python3 python3-venv ffmpeg

if [ ! -d "$MUSIC_DIR" ]; then
  mkdir -p "$MUSIC_DIR"
  chown "$RUN_USER": "$MUSIC_DIR"
fi

mkdir -p "$INSTALL_DIR"
rm -rf "$INSTALL_DIR/server"
cp -r "$SRC_DIR" "$INSTALL_DIR/server"
python3 -m venv "$INSTALL_DIR/venv"
"$INSTALL_DIR/venv/bin/pip" install --upgrade pip
"$INSTALL_DIR/venv/bin/pip" install -r "$INSTALL_DIR/server/requirements.txt"

cat > /etc/systemd/system/mwewsic.service <<UNIT
[Unit]
Description=Mwewsic - serveur de musique
After=network-online.target
Wants=network-online.target

[Service]
User=$RUN_USER
WorkingDirectory=$INSTALL_DIR/server
Environment=MWEWSIC_MUSIC_DIR=$MUSIC_DIR
# venv/bin en premier : yt-dlp y trouve deno (nécessaire pour YouTube).
Environment=PATH=$INSTALL_DIR/venv/bin:/usr/local/bin:/usr/bin:/bin
ExecStart=$INSTALL_DIR/venv/bin/uvicorn mwewsic_server.main:app --host 0.0.0.0 --port $PORT
Restart=on-failure

[Install]
WantedBy=multi-user.target
UNIT

# Mise à jour automatique de yt-dlp chaque semaine (YouTube change souvent).
cat > /etc/systemd/system/mwewsic-yt-dlp.service <<UNIT
[Unit]
Description=Mwewsic - mise à jour de yt-dlp

[Service]
Type=oneshot
ExecStart=$INSTALL_DIR/server/deploy/update-yt-dlp.sh
UNIT

cat > /etc/systemd/system/mwewsic-yt-dlp.timer <<UNIT
[Unit]
Description=Mwewsic - mise à jour hebdomadaire de yt-dlp

[Timer]
OnCalendar=Mon *-*-* 04:00:00
Persistent=true

[Install]
WantedBy=timers.target
UNIT

systemctl daemon-reload
systemctl enable mwewsic
systemctl enable --now mwewsic-yt-dlp.timer
systemctl restart mwewsic

IP="$(hostname -I | awk '{print $1}')"
echo
echo "Mwewsic tourne. Adresse à mettre dans l'appli : http://$IP:$PORT"
echo "Mets ta musique dans $MUSIC_DIR, puis : curl -X POST http://localhost:$PORT/api/rescan"
