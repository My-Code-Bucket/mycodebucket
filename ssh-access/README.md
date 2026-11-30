# ssh-access

Zentrale Liste der erlaubten SSH-Schlüssel für `bigslut`, `appbucket` und
`lilbitch` (Benutzer `ubuntu`) – nach dem Einbruch auf bigslut im November
2026 neu aufgesetzt. Jeder Rechner hat einen **eigenen** Schlüssel mit
Passphrase; Server mit fester IP sind zusätzlich per `from="IP"` gebunden.

## Einspielen

```bash
cd ~/mycodebucket && git pull && ./ssh-access/install-keys.sh bigslut
```

(auf appbucket bzw. lilbitch den eigenen Namen angeben). Das Skript prüft
jeden Schlüssel, bricht ab, wenn der PC-Schlüssel fehlen würde, lässt den
eigenen Schlüssel des Rechners weg und sichert die alte Datei.

**Vorher eine zweite SSH-Sitzung offen lassen** und erst schließen, wenn
die Anmeldung mit dem neuen Schlüssel getestet ist.

## Schlüssel hinzufügen oder ersetzen

Nur die **öffentliche** Zeile (`.pub`) in `authorized_keys` eintragen,
committen, auf allen Rechnern `git pull` + `install-keys.sh` ausführen.
