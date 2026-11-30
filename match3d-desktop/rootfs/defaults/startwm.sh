#!/bin/bash
# Ersetzt /defaults/startwm.sh aus linuxserver/webtop.
#
# Problem im Original: Stürzt xfce4-session ab, startet s6 die Sitzung neu,
# aber Hilfsprozesse der alten Sitzung (xfsettingsd, dbus-daemon, gvfsd ...)
# bleiben stehen und halten X-Verbindungen offen. Nach ~80 Abstürzen meldet
# der X-Server "Maximum number of clients reached".
#
# Lösung: Session-D-Bus selbst starten, merken und beim nächsten Start alle
# Prozesse der alten Sitzung beenden. Ausgabe von xfce4-session wird geloggt.

STATE=/tmp/match3d-de-session
LOG=/config/xfce4-session.log

if [ -f "$STATE" ]; then
  # shellcheck disable=SC1090
  . "$STATE"
  if [ -n "${OLD_BUS_ADDR:-}" ]; then
    for env in /proc/[0-9]*/environ; do
      pid=${env#/proc/}; pid=${pid%/environ}
      [ "$pid" = "$$" ] && continue
      if tr '\0' '\n' < "$env" 2>/dev/null | grep -qxF "DBUS_SESSION_BUS_ADDRESS=$OLD_BUS_ADDR"; then
        kill "$pid" 2>/dev/null
      fi
    done
  fi
  [ -n "${OLD_BUS_PID:-}" ] && kill "$OLD_BUS_PID" 2>/dev/null
  sleep 1
fi

# Standard-Einstellungen (wie im Original)
if [ ! -d "${HOME}"/.config/xfce4/xfconf/xfce-perchannel-xml ]; then
  mkdir -p "${HOME}"/.config/xfce4/xfconf/xfce-perchannel-xml
  cp /defaults/xfce/* "${HOME}"/.config/xfce4/xfconf/xfce-perchannel-xml/
fi

eval "$(dbus-launch --sh-syntax)"
printf 'OLD_BUS_ADDR=%q\nOLD_BUS_PID=%q\n' "$DBUS_SESSION_BUS_ADDRESS" "$DBUS_SESSION_BUS_PID" > "$STATE"

# Log klein halten
[ -f "$LOG" ] && [ "$(stat -c %s "$LOG")" -gt 1048576 ] && tail -c 262144 "$LOG" > "$LOG.tmp" && mv "$LOG.tmp" "$LOG"
echo "=== $(date '+%F %T') xfce4-session Start (Bus-PID $DBUS_SESSION_BUS_PID)" >> "$LOG"
exec /usr/bin/xfce4-session >> "$LOG" 2>&1
