# mycodebucket

Small tools repository for standalone utilities.

Each tool lives in its own subfolder.

## Tools

- [uvchat](/home/ubuntu/uvchat/uvchat)
  - desktop helper for Utherverse chat OCR and translation
- [3dxchat-desktop](3dxchat-desktop/)
  - ARM64 Selkies web desktop running 3DXChat via Box64 + Wine (software DirectX)

See also:

- [TOOLS.md](/home/ubuntu/uvchat/TOOLS.md)

## Structure

- keep each tool isolated in its own folder
- avoid mixing tool-specific runtime files across projects
- local configs and virtual environments should stay inside the tool folder
