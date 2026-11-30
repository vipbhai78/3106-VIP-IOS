# Remote Patch Manager client/server contract

The iOS app checks `https://api.panelreseller.shop/v1/patches` for the global
`add_enabled` flag and enabled slots. Each catalog item has `slot`, `name`,
and a relative `download_url`; the app downloads the password-free `.3106`
package and imports it into the existing PatchProjectLibrary. Existing local
enable/restore behavior is retained.

The matching Telegram owner Patch Manager, catalog/download endpoints, and
database support are provided in the companion VIP Telegram License Bot ZIP.
Use that complete backend package; the old standalone API-only patch is not
sufficient. Upload only password-free `.3106` packages. Password-protected
packages continue to use the app's existing password flow when imported
manually, but are not accepted by the remote auto-import workflow.
