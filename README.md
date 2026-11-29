# Copy Drawer — macOS Clipboard History

A lightweight, keyboard-first, menu-bar clipboard manager for macOS.
Copy Drawer keeps a history of what you copy and lets you quickly
navigate, search, and paste previous clipboard contents.

- **Display name:** Copy Drawer (`CopyDrawer` / `copydrawer` in identifiers)
- **Bundle ID:** `com.amrkz.copydrawer`
- **Version:** 1.0.0 (build 1)
- **Platform:** macOS 14.0+ (Sonoma and later, including Sequoia)
- **Binary:** Universal — `arm64 x86_64` (Apple Silicon + Intel)
- **Stack:** Swift 5, AppKit + SwiftUI, **zero external dependencies**
- **Privacy:** local-only. No network, no analytics, no sync, no account.

## Features

| Feature | Present |
|---|---|
| Menu-bar app, no Dock icon (`LSUIElement`) | Yes |
| Clipboard monitor, 0.5 s poll (configurable 0.1–1.0 s) | Yes |
| History limit 200 by default (configurable 50–1000) | Yes |
| Plain text, rich text (RTF preserved), images, files | Yes |
| Instant fuzzy search | Yes — substring + subsequence match |
| Pin items (survive Clear) | Yes — `Cmd+P` |
| Paste / paste as plain text | `Enter` / `Option+Enter` |
| Quick-pick first nine | `Cmd+1…9` |
| Delete item / clear unpinned | `Delete` / `Cmd+Delete` |
| Global hotkey | `Shift+Cmd+C` |
| Ignores concealed / transient copies (password managers) | Yes |
| Per-app ignore list | Yes, in Settings |
| Launch at login | Yes (`SMAppService`) |
| Local storage | App Sandbox container: `~/Library/Containers/com.amrkz.copydrawer/Data/Library/Application Support/CopyDrawer/` |

## Build — on your Mac (Intel MacBook Pro 2019, Sequoia)

**Requirements:** macOS 14+, Xcode 16+ (download from the App Store if needed).

1. Open the `CopyDrawer` project folder on your Mac.
2. Double-click **`CopyDrawer.xcodeproj`** — it opens in Xcode.
3. At the top of the Xcode window, select the scheme **CopyDrawer** and the
   destination **My Mac**.
4. If Xcode asks about signing: select your team in
   **CopyDrawer target > Signing & Capabilities** (Signing: Automatically
   manage signing). The project is set up for Apple team `PK946N7D6L`.
   App Sandbox and the Hardened Runtime are on (required for the Mac App Store).
5. Press **`Cmd+R`** (Product > Run). Copy Drawer appears in the menu bar
   (clipboard icon). There is no Dock icon and no main window — that is
   by design.

To install it permanently: in Xcode choose **Product > Archive**, then
**Distribute App > Copy App**, or simply drag the built
`CopyDrawer.app` from `~/Library/Developer/Xcode/DerivedData/` into
`/Applications/`. A Release build (`Product > Archive`, or scheme set to
Release) is the Universal binary (Intel + Apple Silicon).

## First-launch permissions

Two macOS permissions — both are requested / needed for the full experience:

1. **Accessibility — required for auto-paste.**
   On first launch Copy Drawer shows the system Accessibility prompt.
   Grant it in **System Settings > Privacy & Security > Accessibility >
   Copy Drawer** (unlock with your password, tick Copy Drawer).
   Without it, picking an item still copies it to the clipboard and
   Copy Drawer shows a "Copied — press Cmd+V to paste" banner; you then
   paste manually. Nothing else breaks.
   - You can re-request it from **Settings > Privacy > Request…**.

2. **Login Item — optional, for launch at login.**
   Turn it on in Copy Drawer **Settings > Launch at login**. macOS may ask
   once to confirm adding the login item.

No other permissions are needed. Copy Drawer does not ask for Full Disk
Access, Screen Recording, or network access, and it makes no network
calls at all.

## How to use

- **Copy** anything as usual (`Cmd+C`, screenshot, copy a file in Finder).
  It appears at the top of the history.
- **Summon:** click the menu-bar clipboard icon, or press
  **`Shift+Cmd+C`** from any app.
- **Search:** type in the search field at the top — results filter instantly.
- **Paste:** `Enter` (pastes with formatting), `Option+Enter` (plain text).
- **Quick-pick:** `Cmd+1` … `Cmd+9` pastes the first nine visible items.
- **Pin:** select an item, `Cmd+P`. Pinned items sit in a Pinned section
  at the top and survive Clear History and the history limit.
- **Delete:** `Delete` removes the selected item. `Cmd+Delete` clears all
  unpinned history.
- **Right-click the menu-bar icon:** Settings…, Clear History, Quit.
- **Context menu on any row:** Paste, Paste as Plain Text, Copy Only,
  Pin/Unpin, Delete.

## Settings

Right-click the menu-bar icon > **Settings…**

- History size (50–1000), clipboard check interval (0.1–1.0 s)
- Launch at login
- Hotkey display (`Shift+Cmd+C` — fixed in v1)
- Ignored apps — add a bundle ID (e.g. `com.1password.1password`) or an
  app name; copies from those apps are never stored
- Storage location display, Accessibility status, Clear History

## Privacy

- History is a local JSON file + PNGs under the App Sandbox container
  (`~/Library/Containers/com.amrkz.copydrawer/Data/Library/Application Support/CopyDrawer/`).
  Delete that folder to wipe everything. An older unsandboxed history at
  History from a previous unsandboxed install (a same-level Application Support folder under the old product name) is not read automatically.
- Copies flagged `org.nspasteboard.ConcealedType` /
  `org.nspasteboard.TransientType` are never stored — this is how
  1Password, Bitwarden and Apple Passwords stay out of history. If a
  password manager clears its own copy, nothing was kept.
- No analytics SDK, no crash reporter, no network code anywhere in the
  Swift sources (no `URLSession` in any `.swift` file).

## Project layout

```
CopyDrawer.xcodeproj/            Xcode project (macOS 14.0, Universal)
CopyDrawer/
  CopyDrawerApp.swift            @main — SwiftUI App, no main window
  AppDelegate.swift             Wires store + monitor + hotkey + popover
  ClipboardItem.swift           History model (Codable) + fuzzy match
  ClipboardMonitor.swift        0.5 s pasteboard poll, privacy filters
  HistoryStore.swift            Local JSON store + PNG image store
  PasteboardService.swift       Pasteboard write + Cmd+V via CGEvent
  HotKeyManager.swift           Carbon RegisterEventHotKey (Shift+Cmd+C)
  PopoverController.swift       Menu-bar item, popover, right-click menu
  LaunchAtLogin.swift           SMAppService launch at login
  Info.plist                    LSUIElement, category, copyright, export compliance
  CopyDrawer.entitlements        App Sandbox (Mac App Store)
  SearchNormalizer.swift         Arabic-aware search folding + RTL detection
  SecretDetector.swift           Token/key detection, masking, expiry policy
  HistoryVault.swift             AES-GCM history encryption and safe migration
  PasteRules.swift               Per-destination paste behaviour
  TrackerURLCleaner.swift        Denylist cleanup of tracker query parameters
  SourceJump.swift               Open a copied http(s) link or switch to the source app
  ClipboardDiff.swift            Line- and word-level diff of two text clips
  Views/ClipboardDiffView.swift  Compare sheet
  CopyDrawerIntents.swift        Shortcuts / Siri / Spotlight entities
  CopyDrawerFocusFilter.swift    Focus filter (pause capture)
  CopyDrawerAppearance.swift     Materials, with a macOS 26 glass fallback
  ClipIntelligence.swift         Optional on-device summaries (macOS 26+)
  PrivacyInfo.xcprivacy         No tracking; UserDefaults reason CA92.1
  Assets.xcassets/              AppIcon (all sizes) + AccentColor
  Views/
    HistoryListView.swift       Popover: search + list + keyboard
    RowView.swift               One history row (icon, preview, time, pin)
    SettingsView.swift          Settings window
```

## Assumptions (decided, not asked)

- **macOS only** — no iPhone version (iOS cannot monitor the clipboard in the background).
- **Hotkey is fixed** at `Shift+Cmd+C` in v1. A rebindable hotkey UI is a later item, not in this build.
- **App Sandbox and Hardened Runtime are on**, as required for the Mac
  App Store. The pasteboard monitor, the Carbon global hotkey, and
  `SMAppService` launch-at-login work inside the sandbox. Auto-paste
  still uses a CGEvent Cmd+V, which needs Accessibility (a TCC prompt,
  not a sandbox entitlement); without it, picking an item copies it and
  shows “Copied — press Cmd+V”. File copies store path strings only —
  the app does not read arbitrary file contents.
- **No sync / iCloud.** History stays on this Mac.
- **Compare two clips.** The row menu can compare two text items and highlight lines or words that were added or removed.
- **Jump back to source.** If a clip recorded the source app or an http(s) URL that was already on the pasteboard, the row menu can switch to that app or open the link. File URLs are not opened.
- **URL tracker cleanup.** Known campaign and click-id parameters are stripped from copied http(s) links. Other query items are kept.
- **Per-app paste rules.** Choose, for a destination app, whether paste uses default behaviour, always goes as plain text, or only copies (no auto-paste).
- **Encrypted history (optional).** History can be encrypted on this Mac with a Keychain key. Unlock uses Touch ID when available, or your Mac password. Cancelling authentication never deletes history.
- **Auto-expiring secrets.** Tokens and private keys are masked in the list and, by default, deleted after 15 minutes (pinned items are kept). The delay is configurable, or can be turned off.
- **Arabic-aware search.** Queries match Arabic text with or without tashkeet, and alef / taa marbuta / yeh forms are folded together. Rows whose text is right-to-left lay out the preview accordingly; chrome stays left-to-right.
- **Shortcuts, Siri and Spotlight.** The app exposes App Intents to open the
  history, search it, fetch the latest clip, and copy an item back to the
  clipboard. An optional, off-by-default setting (macOS 15+) can show history
  in Spotlight on this Mac only. A Focus filter can pause capture while a
  Focus is on.
- **Appearance.** The interface uses system materials. Liquid Glass and
  on-device Apple Intelligence summaries are compiled only with a macOS 26
  SDK and run only on supported hardware; they are off or fall back on
  earlier systems.
- **Images are stored as PNG files**, not in the JSON, so history.json
  stays small.

## Verified

- **First Xcode build succeeded 2026-11-29** on Intel MacBook Pro 2019,
  macOS Sequoia. The app runs from the menu bar.
- **Accessibility prompt appeared on first launch; after granting it,
  auto-paste works.** Without it, picking an item still copies it and
  shows a "Copied — press Cmd+V to paste" banner.
- The Carbon hotkey (`Shift+Cmd+C`) and `SMAppService` launch-at-login
  paths are standard macOS APIs; their live behaviour beyond the
  first run is still to be confirmed separately if you enable them.
