# Remote Patch Manager client changes

The Features screen now checks the configured Vexora API for the global ADD visibility flag.
Quick Patch slots fetch enabled remote `.3106` packages and import changed packages into the existing PatchProjectLibrary. Existing local enable/restore behavior is retained.

API base URL currently follows the existing app configuration: `https://api.panelreseller.shop`.

Only password-free `.3106` packages should be uploaded. A password-protected package will still invoke the app's existing password flow.
