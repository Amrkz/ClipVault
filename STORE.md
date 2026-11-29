# Copy Drawer — Mac App Store checklist

Branch `appstore`. Details and context: [`STORE-HANDOFF.md`](STORE-HANDOFF.md).
`[x]` = present in the working tree. Nothing here has been run or uploaded yet.

## 1. Project setup
- [x] App Sandbox on (`com.apple.security.app-sandbox`), no other entitlements
- [x] Hardened Runtime on
- [x] `DEVELOPMENT_TEAM` set (`PK946N7D6L`), Automatic signing
- [x] Bundle ID: `com.amrkz.copydrawer`
- [x] `LSApplicationCategoryType` = productivity
- [x] `NSHumanReadableCopyright` set
- [x] `ITSAppUsesNonExemptEncryption` = false
- [x] `PrivacyInfo.xcprivacy` added to the project and Resources phase
- [ ] Version / build number decided (now 1.0.0 / 1; bump build for every upload)
- [ ] Minimum macOS confirmed (14.0)

## 2. Works inside the sandbox (test on a Release build)
- [x] `codesign -d --entitlements - --xml CopyDrawer.app` shows the sandbox key (local Release, 29 Nov 2026, Asia/Riyadh)
- [x] Menu-bar icon appears (status item 34×24, layer 25); popover not re-opened in this verification
- [ ] Copying text, rich text, an image and a file all record
- [ ] Shift+Cmd+C hotkey works from another app
- [ ] Search, pin (Cmd+P), delete, clear unpinned
- [ ] Enter / Option+Enter paste; **auto-paste works with Accessibility granted**
- [ ] Without Accessibility: item is copied and the "press ⌘V" notice shows
- [ ] Settings opens; history size, launch at login, ignored apps work
- [ ] History persists across relaunch (in the sandbox container)
- [ ] Password-manager copies (concealed/transient) are ignored
- [ ] No sandbox violations: `log stream --predicate 'sender == "Sandbox"'` while testing

## 3. Data and privacy
- [ ] `PrivacyInfo.xcprivacy` matches real API use (UserDefaults, file timestamps, etc.)
- [ ] No tracking, no collected data types declared
- [ ] Decide on migrating old unsandboxed history (the unsandboxed predecessor used Application Support under the old product name; sandboxed data is under the com.amrkz.copydrawer container)
- [ ] Privacy policy page published (can be on GitHub Pages: "everything stays on your Mac")

## 4. Signing and accounts
- [ ] Paid Apple Developer Program membership active
- [ ] Apple Distribution / Mac App Distribution certificate installed
- [ ] Mac App Store provisioning profile for `com.amrkz.copydrawer`
- [ ] App record created in App Store Connect (same bundle ID)

## 5. Archive and upload
- [ ] Product → Archive (Release, universal arm64 + x86_64)
- [ ] Organizer → Validate App passes
- [ ] Distribute App → App Store Connect uploads
- [ ] Build appears in TestFlight / the app version page

## 6. Listing
- [ ] Name, subtitle, description, keywords
- [ ] Support URL and privacy policy URL
- [ ] Category: Productivity
- [ ] Screenshots (popover list, search, Settings) at an accepted Mac size
- [ ] 1024×1024 icon (already in the asset catalog)
- [ ] Age rating questionnaire
- [ ] Price and availability
- [ ] Export compliance: no non-exempt encryption

## 7. App Review
- [ ] Review notes: menu-bar app with no Dock icon; data stays on device;
      Accessibility is optional and only enables auto-paste; password-manager
      copies are ignored
- [ ] Contact details filled in
- [ ] Submit for review

## Guardrails
- Bundle ID is `com.amrkz.copydrawer`. Display name is Copy Drawer. Do not add network code or third-party dependencies.
- No third-party dependencies, no network code.
- Keep the copy-only fallback.
- Never commit `build/`, DerivedData, `history.json` or signing material.
