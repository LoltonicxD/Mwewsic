#!/usr/bin/env bash
# Installe le serveur Mwewsic sur un Raspberry Pi (Raspberry Pi OS).
# Usage : sudo ./deploy/install.sh  (depuis le dossier server/)
set -euo pipefail

INSTALL_DIR=/opt/mwewsic
SRC_DIR="$(cd "$(dirname "$0")/.." && pwd)"

apt-get update
apt-get install -y python3 python3-venv

mkdir -p "$INSTALL_DIR"
rm -rf "$INSTALL_DIR/server"
cp -r "$SRC_DIR" "$INSTALL_DIR/server"
python3 -m venv "$INSTALL_DIR/venv"
"$INSTALL_DIR/venv/bin/pip" install --upgrade pip
"$INSTALL_DIR/venv/bin/pip" install -r "$INSTALL_DIR/server/requirements.txt"

cp "$INSTALL_DIR/server/deploy/mwewsic.service" /etc/systemd/system/mwewsic.service
systemctl daemon-reload
systemctl enable --now mwewsic

echo "Mwewsic tourne sur http://$(hostname -I | awk '{print $1}'):8080"
echo "Modifie /etc/systemd/system/mwewsic.service pour changer l'utilisateur ou le dossier de musique."
