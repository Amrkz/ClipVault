# Copy Drawer — Mac App Store handoff

State of the Mac App Store preparation, for the next session (or human).
Branch: `appstore` (based on `main` @ `63e3df0`). **Committed locally, not
pushed.** Nothing has been uploaded to App Store Connect.

## Already done

| Area | Change |
|---|---|
| Name | Display name **Copy Drawer**; product / target / scheme `CopyDrawer`; bundle ID `com.amrkz.copydrawer`. |
| Sandbox | `CopyDrawer.entitlements` sets `com.apple.security.app-sandbox = true`. No other entitlements. Hardened Runtime is on. |
| Team | `DEVELOPMENT_TEAM = PK946N7D6L` in both target configs (Debug + Release), Automatic signing. |
| Metadata | `Info.plist`: category `public.app-category.productivity`, copyright string, `ITSAppUsesNonExemptEncryption = false`. |
| Privacy manifest | `PrivacyInfo.xcprivacy` in the project and in the Release bundle Resources. |
| Storage | History lives in the sandbox container: `~/Library/Containers/com.amrkz.copydrawer/Data/Library/Application Support/CopyDrawer/`. |
| Files | `ClipboardMonitor` / `PasteboardService` store file **path strings only** and never read file contents (the sandbox would block it). If no URLs can be rebuilt, paste falls back to the path text. |
| System APIs | App Intents / App Shortcuts, Focus filter (pause capture), opt-in Spotlight indexing (`IndexedEntity`, macOS 15+), SwiftUI materials. Liquid Glass and on-device summaries are compiled only with a macOS 26 SDK (`#if compiler(>=6.2)` / `#available`) and stay optional. |
| Docs | `README.md`, `AGENTS.md`, and these store notes describe the sandboxed Copy Drawer build. |

## Local Release verification (29 Nov 2026, about 2:24 PM Asia/Riyadh)

Built `CopyDrawer.app` (universal arm64 + x86_64, Release, scheme `CopyDrawer`, Xcode 16.4 / macOS 15.5 SDK) from `~/Developer/CopyDrawer/src`. Apple Development signature, team `PK946N7D6L`, Hardened Runtime, sandbox entitlement present (`get-task-allow` is expected on a local Development-signed Release). Launched, confirmed the menu-bar status item (owner “Copy Drawer”, layer 25, 34×24), and a unique `pbcopy` string appeared in the new container `history.json`. Then quit the app.

The popover, hotkey, search, pin, images, launch-at-login, and auto-paste path were not re-exercised in that launch.

## Not done yet (in order)

1. **Finish sandbox behaviour checks** that this pass did not repeat: Shift+Cmd+C, search, pin, images, Settings, launch at login, and auto-paste (`CGEvent` Cmd+V needs Accessibility). If auto-paste cannot run under the sandbox, the copy-only banner is the documented fallback and App Review should be told.
2. **Old history is not migrated.** An unsandboxed install of the previous app name kept history in Application Support under that old name. The sandboxed app starts empty (new bundle ID, new container). Decide: ignore, or document a manual copy.
3. **Check `PrivacyInfo.xcprivacy` contents** against what the app really uses (e.g. `UserDefaults` required-reason API `CA92.1`; no tracking, no collected data types). Spotlight / Focus / App Intents stay local; optional Apple Intelligence is on-device and off unless supported and enabled.
4. **Signing for the store:** needs an *Apple Distribution* / *Mac App Distribution* identity and a Mac App Store provisioning profile for `com.amrkz.copydrawer`. Only an *Apple Development* identity exists on this Mac today (`security find-identity -v -p codesigning`). Requires a paid Apple Developer Program membership.
5. **App Store Connect:** create the app record (bundle ID `com.amrkz.copydrawer`), then Product → Archive → Distribute App → App Store Connect.
6. **Listing assets:** name, subtitle, description, keywords, support URL, **privacy policy URL** (everything is local, no network), screenshots (popover list, search, Settings), age rating, 1024×1024 icon (already in the asset catalog).
7. **App Review notes** (suggested): menu-bar app with no Dock icon (`LSUIElement`); all data stays on device; Accessibility is optional and only enables auto-paste, otherwise the item is copied and the user presses Cmd+V; password-manager copies (concealed/transient types) are ignored; Spotlight indexing is opt-in; Apple Intelligence summaries are optional and on-device.
