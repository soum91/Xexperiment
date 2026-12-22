# Changelog

## 12.44 (29) — 2026-12-21 — experimental build
- Reset the build 28 forced Safari preference once to restore X’s in-app browser default. Add a saved Link Browser selector in tweak settings; preserve the native explicit browser action.
- Resolve exact t.co links from native X expanded-URL routing parameters or URL entities already delivered to the app. No third-party resolver, no URL guessing, no forwarding original request headers to expanded origins. Unknown destinations retain normal routing.
- Size the floating Grok window itself to the panel, rather than reassigning private child-view frames inside a screen-sized window. Preserve the native controller, bubble, and native handoff.
- Final ARM64 runtime compiled successfully in run 50835726989. Runtime SHA-256 `98ab22efb1069393c875013b7b1a98db3b52b35e01c62c6718aed58f5050487d`. IPA ZIP integrity and unchanged main executable/login/ad-filter/runtime24 verified. IPA size 304330002 bytes; SHA-256 `a39243a2a32f677ce3f339378a17b319e24da8db6b758766f2e9b8f5bb1bfa9f`. No on-device validation yet. Runtime changes: a611654e75a627476db92c4d548edda7eb005b87 and ebb6715ad865aa78ea692714cb37c2a7abf6ff29.n 50834051520); packaging test passed against the SHA-256-verified build 28 IPA. The final source adds explicit Safari initializer ownership handling; final runner attempts 50834249215 and 50835726989 are queued. No final IPA published or on-device validation performed.

## 12.44 (28) — 2026-12-15 — experimental Drive build
- Scope floating Grok layout normalization to the native Grok view ancestry; restore original layout on handoff.
- Disable touches and detach the floating window before returning to the native Grok tray.
- Restore visible view counts and select system Safari for external links by default through a one-time settings migration.
- Tune X video CDN AVPlayer items to a maximum 1.8 Mbps bitrate and an eight-second requested forward buffer, preserving any lower existing bitrate cap and build 24 playback logic. Actual buffering behavior requires device testing.
- Compilation succeeded in GitHub Actions run 49619960207, attempt 2. Runtime SHA-256: `e58dc7b98dcfc04313f852ab0bd32a696604e285f8acca49ee38b7788fcd5618`.
- Replaced only the UI runtime and five version plists; verified unchanged main executable, build 24 runtime, login and ad-filter dylibs. IPA ZIP integrity verified, size 304325341 bytes, SHA-256 `b222737109803bb7e39fce6b207a3e951270a3592eb38b040f509db27c672bf8`. All seven parts uploaded privately to Drive. On-device functionality not yet verified.

## 12.44 (27) — 2026-12-06 — experimental Drive build
- Removed the per-query Grok chooser. Native popup is the default; floating mode is selected in Grok Presentation settings.
- Restored the build 25 full native-controller containment path rather than detaching an inner controller. Added native-to-floating and floating-to-native controls which reuse the same controller; lifecycle and conversation retention need device testing.
- Added a draggable 52-point minimized bubble, compact system-material header, continuous corners, double-tap expansion, and preferred content size updates. Native tray sizing may still need device-specific fixes.
- Retained the labeled watch-history settings and build 24 playback runtime. Main executable and login/ad-filter dylibs are byte-identical to build 26.
- GitHub Actions compilation succeeded (run 47702024244). Runtime SHA-256 `d1ad1ad9ed9b765b3a9b463247dda36c933dd10abc46e3fdc4d6d29239db46ef`.
- Full IPA ZIP verification passed: 304320493 bytes, SHA-256 `b782fab20434242304e40bedeb06f720e585eba5dcd89f1fa2119028018801aa`. Uploaded seven private Google Drive parts and assembly notebook. Not device-tested. No Grok tab long-press gesture added.

## 12.44 (26) — 2026-12-06 — experimental Drive build
- Added a Grok presentation selector with native popup, floating window and ask-every-time modes. Defaults to asking.
- Reworked floating layout to host the inner native Grok controller rather than the outer tray manager, initialize panel geometry before attaching its view, and constrain the content to the panel on resize. Unsupported controller paths retain native presentation.
- Added labeled Video Watch History and Grok Presentation rows at the top of the existing tweak settings. Retained the existing watch-history store; thumbnail and post-link availability depends on native metadata.
- Replaced only the build 25 UI dylib and version plists. Original executable, build 24 playback runtime, login and ad-filter dylibs remain byte-identical.
- Compiled successfully in GitHub Actions run 47697700424. Runtime SHA-256 `169afd5174ca5341fa4a035ba0c862701a156695685cc8668b521602efb8c1e3`.
- Full IPA ZIP verification passed: 304318254 bytes, SHA-256 `a71fd727628730dd709edd6fccee1e329c8d0ef81b5c3011a7362d16746abf53`. Uploaded seven private Drive parts and added the assembly notebook. Floating layout and settings interaction remain unverified on device.

## 12.44 (25) — 2026-12-06 — experimental Drive build
- Added an independent, nonmodal Grok window for identified native Grok controller presentations, with draggable header, resize handle, expand, minimize and close. Unmatched presentation paths retain native behavior; native controller containment and touch pass-through require device validation.
- Added Video Watch History via the history button in the tweak settings navigation bar. Reads build 24 local scrobbles, with search, watched duration, timestamps, position, JSON sharing, and thumbnails and original-post links when native player/model association is available. Existing anonymous entries retain their playback data. Automatic resume seeking and author metadata are not implemented.
- Preserved build 24's runtime and playback logic, existing ad-filter and login libraries byte-for-byte; added an independent X25 ARM64 runtime and its Mach-O load command.
- Compiled successfully on GitHub Actions (run 47695005644) after linking CoreGraphics. Runtime SHA-256 `f9da223355e0672449be0454f180d9edc0daabc90274a0dd7b5db896f71ff0b5`.
- Updated app and four extension build numbers to 25; verified IPA ZIP integrity and unchanged original executable code. Full IPA: 304312076 bytes, SHA-256 `0e940aea2dde97e7ada13133c6e34fde4ebc80f54019e94e578e6bdeed6d1021`. Uploaded seven private Google Drive parts and added the build 25 assembly notebook. Device behavior not yet validated; no GitHub release IPA asset.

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

