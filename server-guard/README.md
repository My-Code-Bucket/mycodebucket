# server-guard

Einfache Einbruchserkennung für Linux-Server (Ubuntu). Läuft alle 5 Minuten
per systemd-Timer als root und schickt bei Auffälligkeiten eine Mail.
Entstanden nach dem Miner-Befall auf `bigslut` (November 2026).

## Was geprüft wird

| Prüfung | Schlägt an bei |
|---|---|
| SSH-Logins (`/var/log/auth.log`, sonst journald) | Login von IP/Host außerhalb `SSH_ALLOWED_SOURCES`, Login mit Passwort, Login mit Schlüssel, der in keiner `authorized_keys` steht |
| Prozesse (Host **und** alle Container) | Programm läuft aus dem Speicher (`memfd`) oder aus gelöschter Datei in `/tmp`; unsichtbare Zeichen im Namen; Namen wie `xmrig`, `kswapd`/`kworker` als normales Programm, Traffmonetizer (`.tm/cli`); dauerhaft hohe CPU (außer `CPU_ALLOWED_REGEX`) |
| Last | 15-Minuten-Load über Kerne × `LOAD_FACTOR` |
| Netzwerk | neuer Port, der nicht nur auf localhost lauscht; Verbindungen zu typischen Mining-Ports |
| Docker | neuer Container mit `privileged`, `pid=host`, `net=host` oder eingebundenem `docker.sock` bzw. `/` |
| Systemdateien | Änderung an Benutzern/Gruppen, sudoers, sshd-Konfiguration, `authorized_keys`, Cron, systemd-Units, `ld.so.preload`, Profilen |
| `/tmp`, `/var/tmp`, `/dev/shm` (Host und Container) | neue ausführbare Datei |

Zustände (Ports, Docker, Dateien, tmp) werden mit einem gespeicherten
**Normalzustand** verglichen; jede Änderung wird einmal gemeldet und danach
als normal übernommen. Dieselbe Warnung kommt frühestens nach
`REALERT_HOURS` erneut. Lange Token in Prozessaufrufen werden in Mails
maskiert.

## Installation

```bash
cd mycodebucket/server-guard && sudo ./install.sh
```

Dann:

1. `sudo nano /etc/server-guard/guard.conf` – `HOST_LABEL` und
   `SSH_ALLOWED_SOURCES` (IPs/Hostnamen der eigenen Rechner) anpassen.
2. Gmail-App-Passwort anlegen (Google-Konto → Sicherheit →
   Bestätigung in zwei Schritten → <https://myaccount.google.com/apppasswords>)
   und in `sudo nano /etc/server-guard/msmtprc` eintragen.
3. `sudo server-guard --test-mail`
4. `sudo systemctl enable --now server-guard.timer`

Der erste Lauf erfasst den Normalzustand und schickt „Überwachung aktiv“
mit allem, was schon beim Start auffällig war.

## Bedienung

```bash
sudo server-guard --dry-run     # jetzt prüfen, nur anzeigen
sudo server-guard --accept      # eigene Änderung (neuer Port, neuer Key …) als normal übernehmen
sudo server-guard --test-mail   # Mailversand testen
systemctl list-timers server-guard.timer
journalctl -u server-guard -n 50
```

## Grenzen

- Ein Angreifer mit root-Rechten kann server-guard abschalten oder Logs
  fälschen. Die Mail kommt aber, solange er das nicht gezielt tut – und die
  „Überwachung aktiv“-Mail nach einem Neustart fällt auf, wenn sie fehlt.
- Das Gmail-App-Passwort liegt auf dem Server. Am besten ein eigenes
  Gmail-Konto nur zum Versenden nehmen.

## SSH-Zugang zwischen den Servern

Jeder Rechner bekommt einen **eigenen** Schlüssel; in `authorized_keys`
wird er mit `from="IP"` auf die IP dieses Rechners beschränkt. Ein
gestohlener Server-Schlüssel nützt damit von anderswo nichts.

```text
# ~/.ssh/authorized_keys auf jedem Server
ssh-ed25519 AAAA… r00t-pc-2026-11                         # Windows-PC (mit Passphrase)
from="141.147.3.23" ssh-ed25519 AAAA… ubuntu@bigslut-2026-11
from="152.70.17.51" ssh-ed25519 AAAA… ubuntu@appbucket-2026-11
from="<IP lilbitch>" ssh-ed25519 AAAA… ubuntu@lilbitch-2026-11
```
