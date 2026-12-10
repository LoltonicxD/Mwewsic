#!/usr/bin/env bash
# Met à jour yt-dlp (à faire quand les téléchargements échouent : YouTube change souvent).
# Usage : sudo ./deploy/update-yt-dlp.sh
set -euo pipefail
/opt/mwewsic/venv/bin/pip install --upgrade "yt-dlp[default,deno]"
systemctl restart mwewsic
echo "yt-dlp est à jour : $(/opt/mwewsic/venv/bin/yt-dlp --version)"
