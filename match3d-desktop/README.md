# match3d-desktop

Browser-Desktop (Selkies / `linuxserver/webtop`) für **ARM64**, z. B. eine
OCI Ampere-A1-Instanz, der den Windows-Client **Match3D Reborn** (3DXChat)
über **Box64 + Wine** ausführt. DirectX wird ohne GPU per
**Mesa (llvmpipe/lavapipe)** auf der CPU gerendert.

> **Erwartung:** Experiment. Mehrfach übersetzt (x86→ARM, Windows→Linux,
> DirectX→OpenGL/Vulkan, GPU→CPU) und daher sehr langsam. Prüfe, ob die
> Nutzungsbedingungen einen dauerhaft eingeloggten Cloud-Client erlauben.

## Bestandteile

| Ebene | Werkzeug |
|---|---|
| Desktop im Browser | Selkies (`lscr.io/linuxserver/webtop:ubuntu-xfce`) |
| x86_64 → ARM64 | Box64 (aus Quellcode gebaut) |
| Windows-API | Wine 11.0, WoW64-Build (Kron4ek), `ncrypt.dll` aus 11.22 |
| DirectX → OpenGL | WineD3D (Standard) |
| DirectX → Vulkan | DXVK (optional, `dxvk-install`) |
| Rendering | Mesa llvmpipe / lavapipe |

## Pfade

| Auf der Instanz | Im Container |
|---|---|
| `match3d-desktop/config/` | `/config` (Home des Users `abc`) |
| `config/.wine/drive_c/Games/Match3D/Match3D Reborn.exe` | Launcher (Standard) |
| `config/.wine/drive_c/Games/Match3D/Data/Game/3DXChat.exe` | Unity-Spiel direkt |
| `config/match3d.conf` | Einstellungen (wird automatisch angelegt) |
| `config/match3d.log` | Log von `match3d-start` |

## Voraussetzungen

- Ubuntu 22.04/24.04 ARM64, **Seitengröße 4096** (`getconf PAGESIZE`)
- Docker mit Compose-Plugin
- ca. 15 GB frei für das Spiel (entpackt ~11 GB) plus ~5 GB für das Image

## Installation

```bash
git clone -b claude/clever-cray-iooxqz https://github.com/my-code-bucket/mycodebucket.git
```
```bash
cd mycodebucket/match3d-desktop && cp .env.example .env
```
In `.env` Passwort setzen und freie Ports wählen (`DESKTOP_HTTP_PORT`,
`DESKTOP_HTTPS_PORT`). Dann:
```bash
docker compose up -d --build
```
Der erste Build dauert ~15 Minuten (Box64 wird kompiliert).

## Verbinden

Ports sind nur auf `127.0.0.1` der Instanz offen. Tunnel vom eigenen Rechner
(Beispiel mit `DESKTOP_HTTPS_PORT=13001`):
```bash
ssh -i <key> -L 13001:localhost:13001 ubuntu@<IP>
```
Dann `https://localhost:13001` öffnen, Zertifikatswarnung bestätigen,
mit `DESKTOP_USER` / `DESKTOP_PASSWORD` anmelden. In der Selkies-Seitenleiste
Auflösung/Framerate niedrig stellen.

## Prüfen

```bash
docker exec -u abc match3d-desktop match3d-check
```
Erwartet: Seitengröße `4096`, Box64- und Wine-Version, Renderer `llvmpipe`.

## Spiel hochladen

Den entpackten Ordner `Match3D Reborn` vom eigenen Rechner hochladen
(Windows-PowerShell, Beispiel):
```powershell
scp -r -i C:\Users\<du>\.ssh\<key> "C:\Match3D Reborn" ubuntu@<IP>:~/match3d-upload
```
Auf der Instanz an die richtige Stelle verschieben und dem Container-User
geben:
```bash
cd ~/mycodebucket/match3d-desktop && U=$(stat -c %u config/.wine) && G=$(stat -c %g config/.wine) && sudo mkdir -p config/.wine/drive_c/Games && sudo mv ~/match3d-upload config/.wine/drive_c/Games/Match3D && sudo chown -R $U:$G config/.wine/drive_c/Games
```
(`config/.wine` existiert nach dem ersten `match3d-check` bzw. Start.)

## Starten

```bash
docker exec -d -u abc match3d-desktop match3d-start
```
Im Browser-Desktop zuschauen; der erste Start kann Minuten dauern.
Log:
```bash
tail -n 30 config/match3d.log
```

### Launcher oder Spiel direkt

Standard ist der Launcher `Match3D Reborn.exe`. Falls der unter Wine nicht
läuft, in `config/match3d.conf` direkt das Unity-Spiel eintragen:
```
GAME_EXE="/config/.wine/drive_c/Games/Match3D/Data/Game/3DXChat.exe"
GAME_ARGS="-force-glcore -screen-fullscreen 0 -screen-width 640 -screen-height 480 -screen-quality Fastest"
```

### Grafik-Modi (nur beim Unity-Spiel direkt)

1. **OpenGL direkt:** `-force-glcore` in `GAME_ARGS` (falls das Spiel mit
   OpenGL gebaut wurde; sonst fällt Unity auf D3D11 zurück).
2. **DirectX 11 über WineD3D:** `-force-glcore` weglassen.
3. **DirectX 11 über DXVK:** zusätzlich einmalig
   `docker exec -u abc match3d-desktop dxvk-install`
   (zurück: `dxvk-uninstall`).

Unity-Log (zeigt die Grafik-API):
```bash
sudo find config/.wine/drive_c/users -name Player.log
```

## Updates des Launchers

Unter Wine kann sich der Launcher nicht selbst ersetzen (Fehler
`update.target_replace` / `UnauthorizedAccessException`). `match3d-start`
ruft deshalb vor jedem Start `match3d-apply-update` auf: Es nimmt das neueste
heruntergeladene Update aus `.local/updates/`, prüft jede Datei gegen die
sha256 im signierten Manifest, ersetzt sie (alte EXE bleibt als `*.old`) und
setzt `.local/update-state.json`. Manuell:

```bash
docker exec -u abc match3d-desktop bash -c '. /etc/match3d.env; match3d-apply-update'
```

## Dauerbetrieb

Mit `AUTOSTART=1` (Standard) startet das Spiel beim Desktop-Start und nach
Absturz/Beenden nach `RESTART_DELAY` Sekunden neu. Nach 5 Abbrüchen in Folge,
die jeweils kürzer als 2 Minuten waren, gibt der Autostart auf. Der Container startet per
`restart: unless-stopped` nach einem Reboot mit. Abschalten: `AUTOSTART=0`
in `config/match3d.conf`.

## Fehlersuche

- Mehr Wine-Ausgaben: `WINEDEBUG=err+all,fixme-all` vor `match3d-start`
- Mehr Box64-Ausgaben: `BOX64_LOG=1` vor `match3d-start`
- Container-Logs: `docker compose logs -f`
- Abstürze der Desktop-Sitzung: `sudo tail -n 50 config/xfce4-session.log`
  (das eigene `startwm.sh` räumt Reste abgestürzter Sitzungen auf, damit der
  X-Server nicht mit "Maximum number of clients reached" vollläuft)
- `ncrypt.dll` stammt aus Wine 11.22: erst dort kann `NCryptImportKey` Schlüssel
  mit Parametern importieren (sonst `CryptographicException 0x80090029` im
  Launcher). Wine 11.22 komplett läuft unter Box64 nicht (Assertion in
  `virtual.c: set_mem_area_state`).
- Icons/Bilder: Ubuntu 26.04 lädt sie über glycin in einer `bwrap`-Sandbox.
  Scheitert `bwrap` im Container, startet ein Fallback (`/usr/bin/bwrap`) den
  Lader ohne Sandbox – sonst stürzen GTK/libwnck und damit die Sitzung ab.
- Wine kann hier nur **64-Bit**-Windows-Programme ausführen; `syswow64` bleibt
  leer, weil Box64 den 32-Bit-Modus von Wine nicht unterstützt.

`config/` und `.env` sind in `.gitignore` – dort liegen Login-Daten.
