import SwiftUI

/// Settings window (opened from the menu-bar right-click menu).
struct SettingsView: View {

    var store: HistoryStore
    var onIntervalChanged: () -> Void

    @AppStorage("historyLimit") private var historyLimit = 200
    @AppStorage("checkInterval") private var checkInterval = 0.5
    @AppStorage("launchAtLogin") private var launchAtLoginStored = false

    @State private var launchAtLogin = false
    @State private var newIgnoredApp = ""
    @State private var ignoredApps: [String] = []
    @State private var showClearedConfirmation = false

    var body: some View {
        Form {
            Section("History") {
                Stepper("Keep up to \(historyLimit) items", value: $historyLimit, in: 50...1000, step: 50)
                Text("Pinned items are never removed by the limit.")
                    .font(.caption)
                    .foregroundColor(.secondary)
                HStack {
                    Text("Check clipboard every")
                    Slider(value: $checkInterval, in: 0.1...1.0, step: 0.1)
                        .onChange(of: checkInterval) { _, _ in onIntervalChanged() }
                    Text(String(format: "%.1f s", checkInterval))
                        .frame(width: 44, alignment: .trailing)
                }
                Text("Storage: \(store.supportDirectory.path)")
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .textSelection(.enabled)
            }

            Section("Startup") {
                Toggle("Launch at login", isOn: $launchAtLogin)
                    .onChange(of: launchAtLogin) { _, value in
                        LaunchAtLogin.setEnabled(value)
                        launchAtLoginStored = value
                    }
            }

            Section("Hotkey") {
                HStack {
                    Text("Summon ClipVault")
                    Spacer()
                    Text(HotKeyManager.hotKeyDescription)
                        .font(.system(.body, design: .monospaced))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(Color(nsColor: .controlBackgroundColor))
                        .cornerRadius(6)
                }
                Text("The hotkey is fixed in this version (Shift + Cmd + C).")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }

            Section("Ignored apps") {
                Text("Copies from these apps are never stored. Add a bundle ID (e.g. com.1password.1password) or an app name.")
                    .font(.caption)
                    .foregroundColor(.secondary)
                HStack {
                    TextField("Bundle ID or app name", text: $newIgnoredApp)
                    Button("Add") {
                        let value = newIgnoredApp.trimmingCharacters(in: .whitespacesAndNewlines)
                        guard !value.isEmpty, !ignoredApps.contains(value) else { return }
                        ignoredApps.append(value)
                        store.ignoredApps = ignoredApps
                        newIgnoredApp = ""
                    }
                    .disabled(newIgnoredApp.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
                if ignoredApps.isEmpty {
                    Text("No ignored apps.")
                        .font(.caption)
                        .foregroundColor(.secondary)
                } else {
                    ForEach(ignoredApps, id: \.self) { app in
                        HStack {
                            Text(app)
                            Spacer()
                            Button(action: {
                                ignoredApps.removeAll { $0 == app }
                                store.ignoredApps = ignoredApps
                            }) {
                                Image(systemName: "minus.circle")
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }

            Section("Privacy") {
                Text("Everything is stored locally on this Mac — no network, no analytics, no sync. Copies marked concealed or transient by password managers (1Password, Bitwarden, Apple Passwords) are ignored automatically.")
                    .font(.caption)
                    .foregroundColor(.secondary)
                HStack {
                    Text("Accessibility (auto-paste):")
                    Text(PasteboardService.shared.isAccessibilityGranted ? "Granted" : "Not granted")
                        .foregroundColor(PasteboardService.shared.isAccessibilityGranted ? .green : .orange)
                    Spacer()
                    if !PasteboardService.shared.isAccessibilityGranted {
                        Button("Request…") {
                            _ = PasteboardService.shared.requestAccessibilityIfNeeded()
                        }
                    }
                }
                .font(.caption)
            }

            Section("Danger zone") {
                HStack {
                    Button("Clear History (keeps pinned)") {
                        store.clearUnpinned()
                        showClearedConfirmation = true
                    }
                    if showClearedConfirmation {
                        Text("Cleared.")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                }
            }
        }
        .formStyle(.grouped)
        .frame(width: 520, height: 560)
        .onAppear {
            ignoredApps = store.ignoredApps
            launchAtLogin = LaunchAtLogin.isEnabled
        }
    }
}
