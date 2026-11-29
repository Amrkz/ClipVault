# Copy Drawer — macOS Clipboard History

Copy Drawer is a keyboard-first menu-bar clipboard history app for macOS.
It keeps what you copy on this Mac and lets you search, pin, and paste it
again with one shortcut.

**Display name:** Copy Drawer (`CopyDrawer` in identifiers)
**Bundle ID:** `com.amrkz.copydrawer`
**Version:** 1.0.0 (build 1)
**Requires:** macOS 14 or later
**Binary:** Universal (`arm64` and `x86_64`)
**Stack:** Swift 5, AppKit and SwiftUI, no external dependencies

There is no Dock icon and no main window. Click the clipboard item in the
menu bar, or press **Shift+Command+C** from any app.

## Features

- **Clipboard history** for plain text, rich text, images, and file paths. The
  default limit is 200 items (50–1000 in Settings). Pinned items stay until
  you unpin them.
- **Fast search**, including Arabic-aware folding (tashkeet, alef / yeh / taa
  forms, and Arabic-Indic digits) and Latin diacritics. Rows whose text is
  right-to-left lay out the preview accordingly.
- **Auto-expiring secrets.** Common tokens and private keys are masked in the
  list and, by default, deleted after 15 minutes. Pin or choose Keep to retain
  one. The delay is configurable, or can be turned off.
- **Optional encrypted history.** History can be encrypted at rest with a
  Keychain key. Unlock uses Touch ID when the Mac has it, or your Mac
  password. Cancelling authentication never deletes history.
- **Per-app paste rules.** For a destination app, paste can use the default
  behaviour, always go as plain text, or only copy (no auto-paste).
- **URL tracker cleanup.** Known campaign and click-id parameters (for
  example `utm_*` and `fbclid`) are stripped from copied http(s) links.
  Other query items are kept. The system clipboard is left alone unless you
  turn rewriting on.
- **Jump back to source.** If a clip recorded the source app or an http(s)
  URL that was already on the pasteboard, the row menu can switch to that
  app or open the link. File URLs are not opened.
- **Compare two clips.** The row menu can compare two text items and
  highlight lines or words that were added or removed.
- **Shortcuts, Siri, and Spotlight.** App Intents can open history, search
  it, fetch the latest clip, and copy an item back. An optional setting
  (macOS 15+, off by default) can show history in Spotlight on this Mac
  only. A Focus filter can pause capture while a Focus is on.
- **System appearance.** The interface uses standard materials. Liquid Glass
  and on-device Apple Intelligence summaries are compiled only with a
  macOS 26 SDK and run only on supported hardware; earlier systems fall back
  or hide those options.

Keyboard: **Return** pastes, **Option+Return** pastes as plain text,
**Command+1…9** quick-picks, **Command+P** pins, **Delete** removes an item,
**Command+Delete** clears unpinned history.

## Privacy

Everything stays on this Mac. There is no network code, no analytics, no
account, and no iCloud sync.

History lives in the App Sandbox container:

`~/Library/Containers/com.amrkz.copydrawer/Data/Library/Application Support/CopyDrawer/`

Delete that folder to wipe stored history and images. A previous
unsandboxed install is not migrated automatically.

Copies marked concealed or transient (the usual signal from password
managers) are never stored. Detected secrets are masked in the list and in
Shortcuts, and are excluded from Spotlight. Spotlight indexing, when you
turn it on, stays on this Mac.

File copies store path strings only. The app does not read the contents of
arbitrary files.

## Permissions

- **Accessibility** is optional and only used for auto-paste (a simulated
  Command+V). On first launch macOS may prompt. Without it, picking an item
  still copies it; Copy Drawer shows a banner asking you to press
  Command+V. You can request the permission again from Settings.
- **Login Item** is optional. Turn on **Launch at login** in Settings.
  macOS may ask once to confirm.
- **Touch ID or your Mac password** is requested only if you encrypt
  history or unlock an encrypted store. Cancelling leaves history as it was.
- **Focus** can include a Copy Drawer filter that pauses capture.
- **Spotlight** listing of history is off until you enable it (macOS 15+).

Copy Drawer does not ask for Full Disk Access, Screen Recording, or network
access.

## Build

Requires macOS 14 or later and Xcode 16 or later.

1. Open `CopyDrawer.xcodeproj` in Xcode.
2. Select the **CopyDrawer** scheme and the **My Mac** destination.
3. In **Signing & Capabilities**, choose your team (the project is set up
   for team `PK946N7D6L`, with App Sandbox and the Hardened Runtime on).
4. Press **Command+R** to run. Copy Drawer appears in the menu bar.

For a universal Release build:

```bash
xcodebuild -project CopyDrawer.xcodeproj -scheme CopyDrawer \
  -configuration Release ARCHS="arm64 x86_64" ONLY_ACTIVE_ARCH=NO
```

Then drag `CopyDrawer.app` into `/Applications`, or use **Product > Archive**.

A small command-line harness for the search normalizer, secret detector,
vault file format, paste rules, URL cleaner, source jump, and diff lives in
`tools/FeatureHarness.swift`.

## Copyright

Copyright © 2026 Dr. Amr Kazzaz. All rights reserved.
