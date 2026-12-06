# Changelog

## 12.44 (25) — development candidate
- Add a separate native Grok overlay window with drag, resize, expand, minimize and close, scoped to identified Grok controller presentations.
- Add a visible local watch history screen in tweak settings, reading build 24 data and supplementing it with playback position, thumbnails and verified post identifiers where available.
- Preserve build 24 runtime and playback hooks. New code is not device-tested.

## 12.44 (24) — 2026-12-06 — experimental Drive build
- Compiled the new ARM64 iOS runtime on GitHub Actions using iOS SDK 18.5 (run 47691347435); runtime SHA-256 `291f8bca4be1f9b619a39d872ea2784e5f3c26576cf1347ff8b13d872217ccd2`.
- Routed navigation settings to the existing local tab editor and restored Communities availability while keeping its default-tab gate off.
- Enabled native Grok analyze-tray and post-query tray feature flags.
- Reverted build 23's forced autoplay background-audio suppression, added muted-video playback-category mixing, and added a guarded AVPlayer seek-completion resume path.
- Enabled the native video activity history feature flag and added experimental local asset-fingerprint watch-duration logging. No new history UI, post-ID mapping, external sync, or confirmed completion/resume behavior.
- Incremented app and four extensions to build 24. Retained the original login-fix library and all executable bytes after the Mach-O load-command header; added the new runtime dylib load command.
- Built and ZIP-verified full IPA, 304273910 bytes, SHA-256 `d609438bfe082e6bd89987aff4183253f4db18f4c606bc4f871d5cd5459dee63`. Uploaded all seven parts to private Google Drive and added the build 24 reassembly notebook. Not tested on device; no GitHub release IPA asset.

## 12.44 (23) — 2026-12-05 — experimental Drive build
- Restored the native autoplay background-audio suppression flag.
- Set Communities visibility to zero and disabled its default tab without changing the Profile tab.
- Disabled the new article WebView, retaining the native in-app browser selection.
- Restored Grok analysis UI gates and stopped the injected tweak hiding the native Ask Grok button. Exact post overflow-menu placement remains unverified.
- Incremented the app and four extensions from build 22 to 23; kept the main executable and login-fix library byte-identical.
- Rebuilt and verified all archive entries. Full IPA SHA-256: `e241a4642bb702cadb22680602561c86e2361e802a68fade9015c3c8530d4905`. Distributed as seven private Drive parts with a checksum-verifying reassembly notebook. No on-device validation or GitHub release asset yet.

## Unreleased (2026-11-19)
- Added automatic full-IPA reconstruction and release workflow.
- Added script to rebuild an experimental X 12.44 IPA from the original user-provided IPA and compiled web-login components.
- Source release tag `source-12.44` triggers `v12.44-b22` output release, ZIP verification, SHA256 checksum, and FlareStore feed refresh.
- No patched IPA has yet been uploaded to GitHub Releases. Device authentication remains unverified.
- Initialized the root FlareStore `repo.json` feed and release-only indexing script.
