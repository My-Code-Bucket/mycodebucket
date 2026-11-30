# Tools

This repository is meant to hold multiple small standalone tools.

## Current Tools

## `uvchat`

- path: [`uvchat/`](/home/ubuntu/uvchat/uvchat)
- purpose: OCR-based Utherverse chat companion window
- status: MVP

## `match3d-desktop`

- path: [`match3d-desktop/`](match3d-desktop/)
- purpose: Selkies browser desktop for ARM64 (OCI Ampere) running Match3D Reborn (3DXChat) via Box64 + Wine with Mesa software rendering
- status: experimental, untested on ARM hardware

## `server-guard`

- path: [`server-guard/`](server-guard/)
- purpose: periodic intrusion checks on the Ubuntu servers with mail alerts via msmtp
- status: tested in a simulated attack, not yet deployed

## Adding A New Tool

Use one subfolder per tool.

Recommended layout:

```text
mycodebucket/
  README.md
  TOOLS.md
  tool-name/
    README.md
    src or app files
    local config example
    launcher scripts
```

## Conventions

- keep each tool self-contained
- keep local runtime files inside the tool folder
- do not commit local secrets
- prefer a short `README.md` inside each tool folder
- keep repo-root files focused on overview and navigation
