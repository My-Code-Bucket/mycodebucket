#!/usr/bin/env bash
# Zeigt den Zustand von Match3D im Container match3d-desktop (auf dem Host ausführen).
#   ~/mycodebucket/match3d-desktop/status.sh
cd "$(dirname "$0")/config" || exit 1
L=.wine/drive_c/Games/Match3D/.local
echo "== Prozesse im Container"
docker exec match3d-desktop ps -eo pid,etime,pcpu,rss,args 2>/dev/null \
  | grep -iE '3DXChat|Match3D|wineserver' | grep -v grep | cut -c1-150 || echo "(keine)"
echo "== match3d.log"
sudo tail -n 4 match3d.log 2>/dev/null
echo "== Start-Historie"
sudo tail -n 4 "$L/launch-history125.jsonl" 2>/dev/null | cut -c1-170
echo "== Startphase"
sudo cat "$L/launcher-startup.json" 2>/dev/null; echo
echo "== letzter Launcher-Fehler"
sudo tail -n 1 "$L/launcher-error.log" 2>/dev/null | cut -c1-300; echo
echo "== Last"
uptime
