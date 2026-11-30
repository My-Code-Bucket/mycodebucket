# mycodebucket

Small tools repository for standalone utilities.

Each tool lives in its own subfolder.

## Tools

- [uvchat](/home/ubuntu/uvchat/uvchat)
  - desktop helper for Utherverse chat OCR and translation
- [ssh-access](ssh-access/)
  - central SSH public key list for bigslut, appbucket and lilbitch plus install script
- [server-guard](server-guard/)
  - intrusion detection for the servers (SSH logins, miners, ports, privileged containers), alerts by mail
- [match3d-desktop](match3d-desktop/)
  - ARM64 Selkies web desktop running Match3D Reborn (3DXChat) via Box64 + Wine (software DirectX)

See also:

- [TOOLS.md](/home/ubuntu/uvchat/TOOLS.md)

## Structure

- keep each tool isolated in its own folder
- avoid mixing tool-specific runtime files across projects
- local configs and virtual environments should stay inside the tool folder
