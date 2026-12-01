#!/usr/bin/env bash
# Tiefere Analyse von Match3D (auf dem Host ausführen):
#   ~/mycodebucket/match3d-desktop/inspect.sh
# Zeigt die vollständigen Startparameter von Launcher/Worker/Spiel und sucht in
# der Launcher-EXE nach Optionen/Umgebungsvariablen zu Zeitgrenzen.
# Lange Tokens/Schlüssel werden maskiert.
G="$(dirname "$0")/config/.wine/drive_c/Games/Match3D"
mask() { sed -E 's/[A-Za-z0-9+\/_=-]{32,}/***/g'; }

echo "== Startparameter der laufenden Prozesse"
docker exec match3d-desktop sh -c '
  for p in $(pgrep -f "Match3D Reborn.exe|3DXChat.exe"); do
    printf "[%s] " "$p"; tr "\0" " " < /proc/$p/cmdline; echo
  done' 2>/dev/null | grep -v pgrep | mask

echo
echo "== Optionen/Begriffe in der Launcher-EXE (Auszug)"
exe="$G/Match3D Reborn.exe"
if [ -f "$exe" ]; then
  { sudo strings -n 6 "$exe"; sudo strings -n 6 -el "$exe"; } 2>/dev/null \
    | grep -E -- '^--[a-z][a-z0-9-]{2,40}$|^MATCH3D_[A-Z0-9_]{3,40}$|^M3D_[A-Z0-9_]{3,40}$|[Ss]tall[A-Za-z]{0,30}|[Ww]indow[A-Za-z]{0,20}[Tt]imeout|[Ss]tartup[A-Za-z]{0,20}[Tt]imeout|[Ww]atchdog' \
    | sort -u | grep -vE "^ |^\"|^,|#" | head -300
else
  echo "Launcher-EXE nicht gefunden: $exe"
fi

if [ "${1:-}" = "--config" ]; then
  echo
  echo "== Begriffe zu Start-Zeitgrenzen in der EXE"
  { sudo strings -n 5 "$exe"; sudo strings -n 5 -el "$exe"; } 2>/dev/null \
    | grep -iE 'startup.?timeout|stall.?budget|restart.?budget|auto.?restart|timeout.?(ms|seconds)|startup.?deadline|wait.?window|window.?wait|stallMs|stallSeconds' \
    | grep -v '^ ' | sort -u | head -60
  echo
  echo "== Einstellungsdateien (.local/*.json, Data/*.json): Schlüssel"
  for f in "$G"/.local/*.json "$G"/Data/*.json; do
    [ -f "$f" ] || continue
    keys=$(sudo python3 -c 'import json,sys
def walk(o,p=""):
    if isinstance(o,dict):
        for k,v in o.items(): yield from walk(v,p+"."+k if p else k)
    elif isinstance(o,list) and o and isinstance(o[0],dict): yield from walk(o[0],p+"[]")
    else: yield p+"="+(str(o)[:40] if not isinstance(o,str) or len(o)<32 else "***")
try:
    print("\n".join(walk(json.load(open(sys.argv[1])))))
except Exception as e: print("(kein JSON:",e,")")' "$f" | head -40)
    printf '%s\n%s\n' "-- ${f##*/Match3D/}" "$keys"
  done
fi
