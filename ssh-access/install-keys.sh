#!/usr/bin/env bash
# Spielt die zentrale Schlüsselliste als ~/.ssh/authorized_keys ein.
#   ./install-keys.sh bigslut|appbucket|lilbitch
# Die alte Datei wird gesichert; der Befehl zum Zurückholen wird ausgegeben.
set -euo pipefail
host=${1:?Aufruf: ./install-keys.sh <bigslut|appbucket|lilbitch>}
src="$(dirname "$0")/authorized_keys"
dst="$HOME/.ssh/authorized_keys"
tmp=$(mktemp)

# Kommentare/Leerzeilen weg, eigenen Schlüssel weglassen
grep -vE '^\s*(#|$)' "$src" | grep -v "@${host}-" > "$tmp"

# Jeder Eintrag muss ein gültiger Schlüssel sein
n=0
while read -r line; do
  key=$(grep -oE '(ssh-ed25519|ssh-rsa|ecdsa-sha2-[a-z0-9-]+) [A-Za-z0-9+/=]+.*' <<<"$line")
  ssh-keygen -lf <(echo "$key") >/dev/null 2>&1 || { echo "Ungültiger Schlüssel: $line" >&2; rm -f "$tmp"; exit 1; }
  n=$((n + 1))
done < "$tmp"
grep -q 'r00t-pc-' "$tmp" || { echo "Abbruch: PC-Schlüssel fehlt, du würdest dich aussperren." >&2; rm -f "$tmp"; exit 1; }

mkdir -p "$HOME/.ssh" && chmod 700 "$HOME/.ssh"
bak="$dst.bak-$(date +%Y%m%d-%H%M%S)"
[ -f "$dst" ] && cp -p "$dst" "$bak"
install -m 600 "$tmp" "$dst"; rm -f "$tmp"

echo "authorized_keys für $host eingespielt ($n Schlüssel):"
ssh-keygen -lf "$dst" | awk '{print "  ", $2, $3, $4}'
[ -f "${bak:-}" ] && echo "Zurückholen falls nötig:  cp -p '$bak' '$dst'"
