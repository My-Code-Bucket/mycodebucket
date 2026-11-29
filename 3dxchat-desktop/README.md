# 3dxchat-desktop

Browser-Desktop (Selkies / `linuxserver/webtop`) für **ARM64**, z. B. eine
OCI Ampere-A1-Instanz, der das Windows-Spiel **3DXChat** über
**Box64 + Wine** ausführt. DirectX wird ohne GPU per **Mesa (llvmpipe/lavapipe)**
auf der CPU gerendert.

> **Erwartung:** Das ist ein Experiment. Es läuft mehrfach übersetzt
> (x86→ARM, Windows→Linux, DirectX→OpenGL/Vulkan, GPU→CPU) und ist deshalb
> sehr langsam. Ob das Spiel startet und eingeloggt bleibt, zeigt erst der Test.
> Prüfe außerdem, ob die Nutzungsbedingungen des Spiels einen dauerhaft
> eingeloggten Cloud-Client erlauben.

## Bestandteile

| Ebene | Werkzeug |
|---|---|
| Desktop im Browser | Selkies (`lscr.io/linuxserver/webtop:ubuntu-xfce`) |
| x86_64 → ARM64 | Box64 (aus Quellcode gebaut) |
| Windows-API | Wine 11.0, WoW64-Build (Kron4ek) |
| DirectX → OpenGL | WineD3D (Standard) |
| DirectX → Vulkan | DXVK (optional, `dxvk-install`) |
| Rendering | Mesa llvmpipe / lavapipe |

## Voraussetzungen auf der Instanz

- **Ubuntu 22.04/24.04 (ARM64)** empfohlen.
- **Seitengröße 4096** – Wine läuft nicht mit 64K-Seiten (z. B. manche
  Oracle-Linux-UEK-Kernel). Prüfen:
  ```bash
  getconf PAGESIZE
  ```
- Docker mit Compose-Plugin:
  ```bash
  curl -fsSL https://get.docker.com | sudo sh
  ```
  ```bash
  sudo usermod -aG docker $USER
  ```
  (danach neu einloggen)

## Installation

```bash
git clone -b claude/clever-cray-iooxqz https://github.com/my-code-bucket/mycodebucket.git
```
```bash
cd mycodebucket/3dxchat-desktop
```
```bash
cp .env.example .env
```
In `.env` ein eigenes Passwort setzen (und bei Bedarf `DESKTOP_HTTP_PORT` /
`DESKTOP_HTTPS_PORT`, falls 3000/3001 schon belegt sind), dann bauen und starten (der erste
Build dauert einige Minuten, Box64 wird kompiliert):
```bash
docker compose up -d --build
```

## Verbinden (SSH-Tunnel)

Die Ports sind absichtlich nur auf `127.0.0.1` der Instanz offen. Auf deinem
eigenen Rechner:
```bash
ssh -L 3001:localhost:<DESKTOP_HTTPS_PORT> ubuntu@<IP-der-Instanz>
```
Dann im Browser `https://localhost:3001` öffnen (Zertifikatswarnung
bestätigen) und mit `DESKTOP_USER` / `DESKTOP_PASSWORD` anmelden.

In der Selkies-Seitenleiste Auflösung und Framerate niedrig stellen
(z. B. 1280×720, 10–15 fps) – das Video-Encoding läuft ebenfalls auf der CPU.

## Erster Test

Im Desktop ein Terminal öffnen:
```bash
3dxchat-check
```
Erwartet: Seitengröße `4096`, eine Box64- und Wine-Version, Renderer
`llvmpipe`, Vulkan-Gerät `llvmpipe` (lavapipe).

## 3DXChat installieren

1. Installer herunterladen – im Desktop-Browser, oder auf der Instanz nach
   `./config/Downloads/` kopieren (das ist im Container `~/Downloads`).
2. Im Desktop-Terminal ausführen (Dateiname anpassen):
   ```bash
   wine ~/Downloads/3DXChat-Setup.exe
   ```
3. Spiel starten:
   ```bash
   3dxchat-start
   ```
   Die EXE wird im Wine-Prefix automatisch gesucht. Wenn nicht, `GAME_EXE`
   in `./config/3dxchat.conf` setzen.
4. Im Spielfenster einloggen. Ob der Login nach einem Neustart erhalten
   bleibt, hängt vom Spiel ab.

Log: `./config/3dxchat.log`.
Unity-Log des Spiels (zeigt u. a. die genutzte Grafik-API):
`~/.wine/drive_c/users/abc/AppData/LocalLow/<Hersteller>/<Spiel>/Player.log`

## Grafik-Modi (in `./config/3dxchat.conf`)

Die Datei wird beim ersten Skriptaufruf angelegt.

1. **OpenGL direkt (Standard):** `GAME_ARGS` enthält `-force-glcore`.
   Am wenigsten Übersetzungsschichten – funktioniert aber nur, wenn das
   Spiel mit OpenGL-Unterstützung gebaut wurde. Sonst fällt Unity auf D3D11
   zurück (steht im `Player.log`).
2. **DirectX 11 über WineD3D:** `-force-glcore` aus `GAME_ARGS` entfernen.
3. **DirectX 11 über DXVK:** zusätzlich zu 2. einmalig
   ```bash
   dxvk-install
   ```
   Zurück zu WineD3D:
   ```bash
   dxvk-uninstall
   ```

Bei Abstürzen den jeweils anderen Modus probieren.

## Dauerbetrieb

Mit `AUTOSTART=1` (Standard) startet das Spiel automatisch, sobald der
Desktop hochfährt, und wird nach Absturz/Beenden nach `RESTART_DELAY`
Sekunden neu gestartet. Der Container selbst startet per
`restart: unless-stopped` nach einem Reboot der Instanz neu.

Zum Deaktivieren `AUTOSTART=0` in `./config/3dxchat.conf` setzen.

## Fehlersuche

- Mehr Wine-Ausgaben: `WINEDEBUG=err+all,fixme-all 3dxchat-start`
- Mehr Box64-Ausgaben: `BOX64_LOG=1 3dxchat-start`
- Container-Logs:
  ```bash
  docker compose logs -f
  ```
- Neu bauen mit anderen Versionen: Build-Argumente in `docker-compose.yml`
  ändern, dann `docker compose up -d --build`.

## Hinweise

- Ungetestet auf echter ARM-Hardware: erstellt ohne Zugriff auf eine
  Ampere-Instanz. Ausgaben von `3dxchat-check` und `3dxchat.log` helfen
  beim Anpassen.
- `./config/` und `.env` sind in `.gitignore` – dort liegen Login-Daten.
