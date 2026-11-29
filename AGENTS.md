# AGENTS.md

Guidance for AI coding agents (and humans) working on Copy Drawer.

## What this is

Copy Drawer is a menu-bar clipboard history manager for macOS.
Swift 5, AppKit + SwiftUI, **zero third-party dependencies**, macOS 14+.
Everything is local: no network, no analytics, no sync.

## Build and run

```sh
# Universal Release build (arm64 + x86_64), team-signed, sandboxed
xcodebuild -project CopyDrawer.xcodeproj -scheme CopyDrawer -configuration Release \
  -derivedDataPath build ARCHS="arm64 x86_64" ONLY_ACTIVE_ARCH=NO build
# Output: build/Build/Products/Release/CopyDrawer.app
# Confirm sandbox + hardened runtime:
#   codesign -d --entitlements - --xml build/Build/Products/Release/CopyDrawer.app
```

- Always pass `ONLY_ACTIVE_ARCH=NO`, or the binary is single-architecture.
- There is no test target. Verify by building, then launching the app.
- Quit a running copy before replacing it: `pkill -x CopyDrawer`.
- `build/` is git-ignored. Never commit build output.

## Layout

| File | Role |
|---|---|
| `CopyDrawerApp.swift`, `AppDelegate.swift` | Entry point; wires store, monitor, popover and hotkey. `LSUIElement` app: no Dock icon, no main window. |
| `ClipboardMonitor.swift` | Polls `NSPasteboard` (default 0.5 s), skips concealed/transient copies and ignored apps. |
| `ClipboardItem.swift` | Item model: text, rich text (RTF), image, files. |
| `HistoryStore.swift` | Persistence (Application Support inside the App Sandbox container, images as PNGs), search, pin, limit. Owns the `UserDefaults` keys. |
| `PasteboardService.swift` | Writes items back to the pasteboard; auto-paste via a simulated Cmd+V (Accessibility; falls back to copy-only). |
| `PopoverController.swift` | Status item, popover, right-click menu, Settings window. |
| `HotKeyManager.swift` | Global hotkey (Shift+Cmd+C) through Carbon. |
| `LaunchAtLogin.swift` | `SMAppService` wrapper. |
| `SearchNormalizer.swift` | Arabic/Latin search folding and RTL detection. |
| `SecretDetector.swift` | Detects tokens/keys, masks previews, expiry policy. |
| `HistoryVault.swift` | AES-GCM at-rest encryption, Keychain key, LocalAuthentication gate. |
| `PasteRules.swift` | Per-destination paste: default, plain text, or copy only. |
| `TrackerURLCleaner.swift` | Strips known tracker query parameters from copied URLs. |
| `SourceJump.swift` | Activates the source app or opens a captured http(s) URL. |
| `ClipboardDiff.swift` | Line- and word-level diff of two text clips. |
| `Views/ClipboardDiffView.swift` | Compare sheet in the history popover. |
| `CopyDrawerIntents.swift` | App Intents, Spotlight entity index (macOS 15+, opt-in). |
| `CopyDrawerFocusFilter.swift` | Focus filter that can pause capture. |
| `CopyDrawerAppearance.swift` | Shared material/glass surface modifier. |
| `ClipIntelligence.swift` | On-device summaries, guarded for macOS 26 / compiler 6.2. |
| `Views/HistoryListView.swift` | Popover: search, list, notice banner, footer, all keyboard handling. |
| `Views/RowView.swift` | One row, plus `Theme` (brand accent `#0A64D8`). |
| `Views/SettingsView.swift` | Settings, one card per topic. |

## Conventions

- **Keep it dependency-free.** Do not add Swift packages.
- **UI follows the design.** Rows are solid-accent when selected, with a
  `⌘1…9` badge; section headers are 11 pt uppercase; Settings is a stack of
  rounded cards. Use `Theme.accent`, not `Color.accentColor`.
- **Keyboard behaviour lives in `HistoryListView`**: Up/Down, Return,
  Option+Return (plain text), Cmd+1…9, Cmd+P, Delete, Cmd+Delete, Esc.
- **Quick-pick numbers must match list order.** A row's `index` is
  `pinned count + position`, the same order as `visibleItems`.
- **App Sandbox stays on** (`com.apple.security.app-sandbox` in
  `CopyDrawer.entitlements`). Add further entitlements only when a feature
  truly needs them. The pasteboard monitor, Carbon hotkey, and
  `SMAppService` launch-at-login need none. Auto-paste is Accessibility,
  not a sandbox entitlement, and must keep working without it
  (“Copied — press Cmd+V”).
- Prefer small, focused edits. Match the surrounding style.

## Gotchas

- **Xcode project is hand-maintained.** Adding a Swift file means adding it to
  `CopyDrawer.xcodeproj/project.pbxproj` (file reference, group, and Sources
  phase). Files in the `Views` group use paths **relative to that group**
  (`path = RowView.swift`, not `Views/RowView.swift`); the wrong form breaks
  the build with `Views/Views/...`.
- **`onKeyPress` needs `phases: .down`** when the closure reads the key
  press. Without `phases:`, SwiftUI picks the zero-argument overload and the
  build fails.
- **Accessibility permission** is required for auto-paste. Without it the item
  is still copied and a banner says to press Cmd+V. The system prompt is shown
  once (`accessibilityPrompted` default), not on every launch.
- The monitor must be paused (`pauseBriefly()`) before the app writes to the
  pasteboard, or it records its own paste.
- Passwords: copies marked concealed/transient (1Password, Bitwarden, Apple
  Passwords) must stay ignored. Do not weaken this.

## Before you finish

1. Build the universal Release configuration with the command above.
2. Confirm both slices: `lipo -archs build/Build/Products/Release/CopyDrawer.app/Contents/MacOS/CopyDrawer`.
3. If you changed UI, launch the app and exercise the popover and Settings.
4. Do not commit secrets, `build/`, or user data.
