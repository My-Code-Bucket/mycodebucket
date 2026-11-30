#!/usr/bin/env bash
# Installiert server-guard. Aufruf im Ordner server-guard:  sudo ./install.sh
set -euo pipefail
cd "$(dirname "$0")"
[ "$(id -u)" = 0 ] || { echo "Bitte mit sudo ausführen." >&2; exit 1; }

apt-get update -q && apt-get install -y -q msmtp ca-certificates iproute2 >/dev/null
install -m 755 server-guard.sh /usr/local/sbin/server-guard
install -d -m 700 /etc/server-guard
[ -f /etc/server-guard/guard.conf ] || install -m 600 guard.conf.example /etc/server-guard/guard.conf
[ -f /etc/server-guard/msmtprc ]    || install -m 600 msmtprc.example    /etc/server-guard/msmtprc
install -m 644 server-guard.service server-guard.timer /etc/systemd/system/
systemctl daemon-reload

echo
echo "Installiert. Als Nächstes:"
echo "  1. sudo nano /etc/server-guard/guard.conf   (HOST_LABEL, erlaubte IPs prüfen)"
echo "  2. sudo nano /etc/server-guard/msmtprc      (Gmail-App-Passwort eintragen)"
echo "  3. sudo server-guard --test-mail            (Testmail)"
echo "  4. sudo systemctl enable --now server-guard.timer"
