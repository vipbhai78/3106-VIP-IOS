# VPS API integration note

The iOS app uses `https://api.panelreseller.shop` for:
- `GET /health`
- `GET /v1/app-config?app_version=...`
- `POST /v1/verify`
- `GET /v1/patches`
- `GET /v1/patches/{slot}/download`

The complete matching backend, Telegram owner Patch Manager, database migrations,
and deployment script are delivered in the companion `VIP-Telegram-License-Bot`
ZIP. Deploy that complete bot/backend project to `/root/vip-license-system/`.

`api.py` in this folder is kept as a reference copy of the integrated API module.
Do not copy it alone onto an older backend: it depends on the companion backend's
`app.db` remote-patch table/functions. Do not overwrite the existing `.env` or
SQLite database. Use the companion ZIP's `install_vps.sh` after preserving both.

The API must be reverse-proxied by HTTPS at `api.panelreseller.shop` to
`127.0.0.1:8000`. Configure Nginx to overwrite `X-Real-IP` with `$remote_addr`.
The iOS source ZIP produces an unsigned IPA and still requires your normal
signing/resigning process before installation.
