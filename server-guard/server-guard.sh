#!/usr/bin/env bash
# server-guard: einfache Einbruchserkennung für einen Linux-Server.
# Läuft per systemd-Timer als root, vergleicht mit einem gespeicherten Stand
# und schickt bei Auffälligkeiten eine Mail.
#
#   server-guard               Prüfung ausführen (vom Timer aufgerufen)
#   server-guard --test-mail   Testmail senden
#   server-guard --accept      aktuellen Zustand als neuen Normalzustand übernehmen
#   server-guard --dry-run     prüfen, Ergebnis nur ausgeben (keine Mail, kein Speichern)
set -u
export LC_ALL=C PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin

CONF=${SERVER_GUARD_CONF:-/etc/server-guard/guard.conf}
# Standardwerte (in guard.conf überschreibbar)
MAIL_TO="mycodebucket@gmail.com"
MAIL_FROM=""
MSMTP_CONF=/etc/server-guard/msmtprc
HOST_LABEL=$(hostname)
SSH_ALLOWED_SOURCES="127.0.0.1 ::1"
CPU_ALERT_PERCENT=80
CPU_ALLOWED_REGEX='^$'
LOAD_FACTOR=1.5
REALERT_HOURS=24
MINING_PORTS="3333 4444 5555 7777 14433 14444 45560 45700"
STATE_DIR=/var/lib/server-guard
# shellcheck disable=SC1090
[ -f "$CONF" ] && . "$CONF"

MODE=run
case "${1:-}" in
  --test-mail) MODE="test" ;;
  --accept)    MODE=accept ;;
  --dry-run)   MODE=dry ;;
  "" ) ;;
  *) echo "Unbekannte Option: $1" >&2; exit 2 ;;
esac

mkdir -p "$STATE_DIR"; chmod 700 "$STATE_DIR"
NOW=$(date +%s)
ALERTS=()      # Zeilen "SCHLUESSEL|Text"
add() { ALERTS+=("$1|$2"); }

# Lange token-artige Zeichenketten und --token-Werte in Ausgaben maskieren
mask() { sed -E 's/(--?(token|password|pass|key|secret)[= ]+)[^ ]+/\1***/Ig; s/[A-Za-z0-9+\/_=-]{32,}/***/g' | cut -c1-200; }

# ---------------------------------------------------------------- SSH-Logins
resolve_allowed() {
  local e
  for e in $SSH_ALLOWED_SOURCES; do
    if [[ $e =~ ^[0-9.]+$ || $e == *:* ]]; then echo "$e"
    else getent ahosts "$e" 2>/dev/null | awk '{print $1}' | sort -u; fi
  done
}
known_fps() {
  local f
  for f in /root/.ssh/authorized_keys /home/*/.ssh/authorized_keys; do
    [ -f "$f" ] && ssh-keygen -lf "$f" 2>/dev/null | awk '{print $2}'
  done
}
ssh_log_lines() {   # Login-Zeilen seit Zeitpunkt $1 (Epoch)
  local since=$1 line ts
  if [ -s /var/log/auth.log ]; then
    grep -hE "sshd(-session)?\[[0-9]+\]: Accepted " /var/log/auth.log 2>/dev/null | while read -r line; do
      if [[ $line =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}T ]]; then ts=$(date -d "${line%% *}" +%s 2>/dev/null)
      else ts=$(date -d "$(cut -c1-15 <<<"$line")" +%s 2>/dev/null); fi
      [ -n "$ts" ] && [ "$ts" -gt "$since" ] && echo "$line"
    done
  else
    journalctl --since "@$since" --no-pager -o short-iso _COMM=sshd _COMM=sshd-session 2>/dev/null
  fi
}
check_ssh() {
  local since allowed fps line user ip fp
  since=$(cat "$STATE_DIR/lastrun" 2>/dev/null || echo $((NOW - 600)))
  allowed=$(resolve_allowed)
  fps=$(known_fps)
  ssh_log_lines "$since" |
    grep -E "Accepted (publickey|password|keyboard-interactive)" |
    while read -r line; do
      user=$(sed -nE 's/.* for (invalid user )?([^ ]+) from .*/\2/p' <<<"$line")
      ip=$(sed -nE 's/.* from ([^ ]+) port .*/\1/p' <<<"$line")
      fp=$(grep -oE 'SHA256:[A-Za-z0-9+/=]+' <<<"$line")
      if ! grep -qxF "$ip" <<<"$allowed"; then
        echo "ssh-ip-$ip-$user|SSH-Login als '$user' von UNBEKANNTER IP $ip ($(cut -c1-25 <<<"$line"))"
      fi
      if [[ $line == *"Accepted password"* || $line == *"keyboard-interactive"* ]]; then
        echo "ssh-pw-$ip-$user|SSH-Login MIT PASSWORT als '$user' von $ip"
      fi
      if [ -n "$fp" ] && ! grep -qxF "$fp" <<<"$fps"; then
        echo "ssh-fp-$fp|SSH-Login mit Schlüssel $fp, der in keiner authorized_keys steht ($ip)"
      fi
    done
}

# ---------------------------------------------------------------- Prozesse
check_procs() {
  local d pid comm exe args argv0
  for d in /proc/[0-9]*; do
    pid=${d#/proc/}
    exe=$(readlink "$d/exe" 2>/dev/null) || continue   # Kernel-Threads haben kein exe
    [ -n "$exe" ] || continue
    comm=$(cat "$d/comm" 2>/dev/null)
    args=$(tr '\0\n\r' '   ' < "$d/cmdline" 2>/dev/null)
    argv0=$(tr '\0' '\n' < "$d/cmdline" 2>/dev/null | head -1)
    if [[ $exe == /memfd:* ]]; then
      echo "proc-memfd-$comm|Prozess $pid '$comm' läuft aus dem Speicher (memfd): $(mask <<<"$args")"
    elif [[ $exe == *"(deleted)" && $exe =~ ^/(tmp|var/tmp|dev/shm|run/user)/ ]]; then
      echo "proc-deleted-$comm|Prozess $pid '$comm' läuft aus gelöschter Datei $exe"
    fi
    # Unsichtbare Zeichen (Zero-Width u. ä.) im Namen/Aufruf oder Nicht-ASCII im Prozessnamen
    if printf '%s %s' "$comm" "$argv0" | grep -qP '\xE2\x80[\x8B-\x8F]|\xE2\x81[\xA0-\xA4]|\xEF\xBB\xBF' \
       || printf '%s' "$comm" | grep -q '[^ -~]'; then
      echo "proc-unicode-$(printf '%s' "$comm" | tr -cd 'a-zA-Z0-9')|Prozess $pid hat unsichtbare/ungewöhnliche Zeichen im Namen: '$(printf '%s' "$comm" | cat -v)'"
    fi
    # Name/Programmdatei, nicht die Argumente (sonst schlägt schon "grep xmrig" an)
    if grep -qiE '(^|[^a-z])(xmrig|xmr-|minerd|cpuminer|kswapd|kworker|kthreadd|traffmonetizer)' <<<"$comm ${exe##*/} ${argv0##*/}" \
       || grep -qE '/\.tm/cli' <<<"$exe $argv0"; then
      echo "proc-name-$(printf '%s' "$comm" | tr -cd 'a-zA-Z0-9')|Verdächtiger Prozess $pid '$comm' (Programm-Datei: $exe): $(mask <<<"$args")"
    fi
  done
  ps -eo pid=,pcpu=,etimes=,comm=,args= | while read -r pid pcpu et comm args; do
    [ "${et:-0}" -gt 300 ] || continue
    [ "${pcpu%.*}" -ge "$CPU_ALERT_PERCENT" ] || continue
    grep -qE "$CPU_ALLOWED_REGEX" <<<"$comm $args" && continue
    echo "cpu-$(printf '%s' "$comm" | tr -cd 'a-zA-Z0-9')|Prozess $pid '$comm' braucht dauerhaft ${pcpu}% CPU: $(mask <<<"$args")"
  done
}

check_load() {
  local l15 n
  l15=$(awk '{print $3}' /proc/loadavg); n=$(nproc)
  if awk -v l="$l15" -v n="$n" -v f="$LOAD_FACTOR" 'BEGIN{exit !(l > n*f)}'; then
    echo "load|Hohe Dauerlast: Load (15 min) $l15 bei $n Kernen. Größte Verbraucher: $(ps -eo comm= --sort=-pcpu | head -3 | tr '\n' ' ')"
  fi
}

check_mining_conns() {
  local p
  for p in $MINING_PORTS; do
    ss -Htnp state established "( dport = :$p )" 2>/dev/null | while read -r _ _ _ peer proc; do
      echo "pool-$peer|Verbindung zu typischem Mining-Port $peer ($(cut -c1-80 <<<"$proc"))"
    done
  done
}

# ---------------------------------------------------------------- Zustände (mit Normalzustand vergleichen)
state_ports() {
  ss -Hltn 2>/dev/null | awk '{print $4}' | grep -vE '^(127\.|\[::1\]|::1)' | sort -u
}
state_docker() {
  command -v docker >/dev/null || return 0
  docker ps -q 2>/dev/null | while read -r id; do
    docker inspect "$id" --format '{{.Name}} privileged={{.HostConfig.Privileged}} pid={{.HostConfig.PidMode}} net={{.HostConfig.NetworkMode}}{{range .Mounts}}{{if eq .Source "/var/run/docker.sock" "/run/docker.sock" "/"}} mount={{.Source}}{{end}}{{end}}' 2>/dev/null
  done | grep -E 'privileged=true|pid=host|net=host|mount=' | sort
}
state_files() {
  local f
  shopt -s nullglob
  for f in /etc/passwd /etc/group /etc/shadow /etc/sudoers /etc/sudoers.d/* \
           /etc/ssh/sshd_config /etc/ssh/sshd_config.d/* /etc/ld.so.preload \
           /etc/crontab /etc/cron.d/* /var/spool/cron/crontabs/* /etc/rc.local \
           /root/.ssh/authorized_keys /home/*/.ssh/authorized_keys \
           /etc/systemd/system/*.service /etc/systemd/system/*.timer \
           /etc/systemd/system/*/*.service /etc/profile.d/* /root/.bashrc /root/.profile; do
    [ -f "$f" ] && printf '%s %s\n' "$(sha256sum "$f" | cut -c1-16)" "$f"
  done | sort
  shopt -u nullglob
}
state_tmpexec() {
  find /tmp /var/tmp /dev/shm -xdev -type f -perm /111 2>/dev/null | sed 's/^/host:/'
  command -v docker >/dev/null || return 0
  docker ps -q 2>/dev/null | while read -r id; do
    local name pid
    name=$(docker inspect -f '{{.Name}}' "$id" 2>/dev/null); pid=$(docker inspect -f '{{.State.Pid}}' "$id" 2>/dev/null)
    [ -n "$pid" ] && [ "$pid" != 0 ] || continue
    find "/proc/$pid/root/tmp" "/proc/$pid/root/var/tmp" "/proc/$pid/root/dev/shm" -xdev -maxdepth 4 -type f -perm /111 2>/dev/null \
      | sed "s|^/proc/$pid/root|${name#/}:|"
  done
}
compare() {   # compare <name> <beschreibung> ; liest aktuellen Zustand von stdin
  local name=$1 what=$2 cur="$STATE_DIR/$1.cur" base="$STATE_DIR/$1.base"
  sort -u > "$cur"
  if [ -f "$base" ]; then
    comm -13 "$base" "$cur" | head -20 | while read -r l; do
      echo "$name-$(sha1sum <<<"$l" | cut -c1-12)|$what NEU/GEÄNDERT: $l"
    done
    if [ "$name" = files ]; then
      comm -23 <(awk '{print $2}' "$base" | sort) <(awk '{print $2}' "$cur" | sort) | head -10 | while read -r l; do
        echo "files-del-$(sha1sum <<<"$l" | cut -c1-12)|Überwachte Datei GELÖSCHT: $l"
      done
    fi
  fi
}
accept_states() {
  local n
  for n in ports docker files tmpexec; do
    [ -f "$STATE_DIR/$n.cur" ] && mv -f "$STATE_DIR/$n.cur" "$STATE_DIR/$n.base"
  done
}

# ---------------------------------------------------------------- Mail
send_mail() {   # send_mail <betreff> ; Text von stdin
  local subject=$1 body
  body=$(cat)
  if [ "$MODE" = dry ]; then printf 'Betreff: %s\n\n%s\n' "$subject" "$body"; return 0; fi
  {
    printf 'To: %s\n' "$MAIL_TO"
    [ -n "$MAIL_FROM" ] && printf 'From: %s\n' "$MAIL_FROM"
    printf 'Subject: =?UTF-8?B?%s?=\nMIME-Version: 1.0\nContent-Type: text/plain; charset=UTF-8\nContent-Transfer-Encoding: 8bit\n\n%s\n' \
      "$(printf '%s' "$subject" | base64 -w0)" "$body"
  } | msmtp -C "$MSMTP_CONF" -t
}

# ---------------------------------------------------------------- Ablauf
collect() {
  check_ssh; check_procs; check_load; check_mining_conns
  state_ports   | compare ports   "Von außen erreichbarer Port"
  state_docker  | compare docker  "Riskanter Container (privileged/pid=host/net=host/docker.sock)"
  state_files   | compare files   "Überwachte Systemdatei"
  state_tmpexec | compare tmpexec "Ausführbare Datei in tmp"
}

if [ "$MODE" = test ]; then
  printf 'Testmail von server-guard auf %s (%s).\nWenn du das liest, funktioniert der Mailversand.\n' "$HOST_LABEL" "$(date '+%F %T %Z')" \
    | send_mail "[server-guard] $HOST_LABEL: Testmail" && echo "Testmail gesendet an $MAIL_TO"
  exit
fi

mapfile -t ALERTS < <(collect | sort -u)

if [ "$MODE" = accept ]; then
  accept_states; echo "$NOW" > "$STATE_DIR/lastrun"
  echo "Aktueller Zustand als Normalzustand übernommen."; exit 0
fi

FIRST=0; [ -f "$STATE_DIR/files.base" ] || FIRST=1

# Bereits gemeldete Auffälligkeiten erst nach REALERT_HOURS erneut melden
touch "$STATE_DIR/sent"
NEW=()
for a in "${ALERTS[@]}"; do
  key=${a%%|*}
  last=$(awk -v k="$key" '$1==k {print $2}' "$STATE_DIR/sent" | tail -1)
  if [ -z "$last" ] || [ $((NOW - last)) -ge $((REALERT_HOURS * 3600)) ]; then NEW+=("$a"); fi
done

if [ "$MODE" = dry ]; then
  printf '%s\n' "${ALERTS[@]#*|}"; echo "(${#ALERTS[@]} Auffälligkeiten, davon ${#NEW[@]} neu zu melden)"; exit 0
fi

if [ "$FIRST" = 1 ]; then
  {
    echo "server-guard ist auf $HOST_LABEL aktiv und prüft ab jetzt regelmäßig."
    echo "Normalzustand erfasst: $(wc -l < "$STATE_DIR/ports.cur") offene Ports, $(wc -l < "$STATE_DIR/docker.cur") riskante Container, $(wc -l < "$STATE_DIR/files.cur") überwachte Dateien."
    [ "${#ALERTS[@]}" -gt 0 ] && { echo; echo "Schon beim Start auffällig:"; printf ' - %s\n' "${ALERTS[@]#*|}"; }
  } | send_mail "[server-guard] $HOST_LABEL: Überwachung aktiv"
elif [ "${#NEW[@]}" -gt 0 ]; then
  {
    echo "server-guard hat auf $HOST_LABEL Auffälligkeiten gefunden ($(date '+%F %T %Z')):"
    echo; printf ' - %s\n' "${NEW[@]#*|}"; echo
    echo "Wenn du die Änderung selbst gemacht hast, auf dem Server ausführen:"
    echo "  sudo server-guard --accept"
    echo "Sonst: Server prüfen. Details: sudo server-guard --dry-run"
  } | send_mail "[server-guard] $HOST_LABEL: ${#NEW[@]} Auffälligkeit(en)"
fi
rc=$?

if [ "$rc" -eq 0 ]; then
  for a in "${NEW[@]}"; do echo "${a%%|*} $NOW"; done >> "$STATE_DIR/sent"
  tail -n 2000 "$STATE_DIR/sent" > "$STATE_DIR/sent.tmp" && mv -f "$STATE_DIR/sent.tmp" "$STATE_DIR/sent"
  accept_states
  echo "$NOW" > "$STATE_DIR/lastrun"
else
  echo "Mailversand fehlgeschlagen (rc=$rc) - Zustand nicht übernommen, nächster Lauf versucht es erneut." >&2
fi
exit "$rc"
