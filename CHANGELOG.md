# Changelog

## 12.44 (24) — development candidate
- Added native runtime source for Grok tray gates, local tab-editor routing, muted-video audio mixing, seek-state preservation, and private playback-duration logging.
- Added iOS SDK compilation workflow; the runtime has not yet been packaged or validated on device.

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
