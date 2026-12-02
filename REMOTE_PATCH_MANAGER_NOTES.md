# Remote Patch Manager — 3 sections / 15 slots

The Telegram owner bot and API expose three remote sections, each with five patch slots. The owner can rename/enable/disable sections; upload/replace/delete each password-free `.3106` package; rename each patch; set its caption/description; and enable/disable individual patches.

`GET /v1/patches` returns `sections[]`, each with `id`, `name`, `enabled`, and five `patches[]` entries. Patch entries contain `slot`, `name`, `description`, `available`, `enabled`, and `download_url` (null when not downloadable). New downloads use `/v1/patches/{section_id}/{slot}/download`. The legacy five-slot catalog and `/v1/patches/{slot}/download` route remain for older app builds.

Global Mode ON returns `add_enabled: false` and `global_lock: true`, causing the iOS app to hide its ADD/import toolbar. Telegram owner uploads remain available. When Global Mode is OFF, the existing local ADD/import menu can be shown.

The iOS app displays remote section and patch names/captions, with the existing pink-purple theme and per-patch ON/OFF controls. It does not expose upload, import, or rename controls inside the remote patch section UI.
