import SwiftUI

/// Settings window (opened from the menu-bar right-click menu).
/// Laid out as one rounded card per topic, following the Copy Drawer design.
struct SettingsView: View {

    var store: HistoryStore
    var onIntervalChanged: () -> Void

    @AppStorage("historyLimit") private var historyLimit = 200
    @AppStorage("checkInterval") private var checkInterval = 0.5
    @AppStorage("launchAtLogin") private var launchAtLoginStored = false

    @State private var launchAtLogin = false
    @State private var newIgnoredApp = ""
    @State private var ignoredApps: [String] = []
    @State private var confirmClear = false
    @State private var pasteRules: [PasteRule] = []
    @State private var newRuleApp = ""
    @State private var newRuleAction: PasteRuleAction = .plainText
    @AppStorage("spotlightIndexingEnabled") private var spotlightIndexing = false
    @AppStorage("secretExpirySeconds") private var secretExpirySeconds = 15 * 60.0
    @AppStorage("stripTrackerParameters") private var stripTrackers = true
    @AppStorage("rewritePasteboardOnClean") private var rewritePasteboardOnClean = false

    private var accessibilityGranted: Bool {
        PasteboardService.shared.isAccessibilityGranted
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                historyCard
                generalCard
                ignoredCard
                pasteRulesCard
                privacyCard
                clearCard
            }
            .padding(16)
        }
        .frame(width: 520, height: 640)
        .background(.regularMaterial)
        .onAppear {
            ignoredApps = store.ignoredApps
            launchAtLogin = LaunchAtLogin.isEnabled
            pasteRules = PasteRules.all()
        }
        .confirmationDialog("Clear history?", isPresented: $confirmClear) {
            Button("Clear (keeps pinned)", role: .destructive) { store.clearUnpinned() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Pinned items are kept.")
        }
    }

    // MARK: - Cards

    private var historyCard: some View {
        card("History") {
            row {
                Text("Keep up to")
                Spacer()
                Text("\(historyLimit) items").fontWeight(.semibold)
                Stepper("", value: $historyLimit, in: 50...1000, step: 50)
                    .labelsHidden()
            }
            divider
            row {
                Text("Check clipboard every")
                Slider(value: $checkInterval, in: 0.1...1.0, step: 0.1)
                    .tint(Theme.accent)
                    .onChange(of: checkInterval) { _, _ in onIntervalChanged() }
                Text(String(format: "%.1f s", checkInterval))
                    .fontWeight(.semibold)
                    .frame(width: 40, alignment: .trailing)
            }
            divider
            note("Pinned items are never removed by the limit. Stored in \(store.supportDirectory.path)")
        }
    }

    private var generalCard: some View {
        card("General") {
            row {
                Text("Launch at login")
                Spacer()
                Toggle("", isOn: $launchAtLogin)
                    .labelsHidden()
                    .toggleStyle(.switch)
                    .onChange(of: launchAtLogin) { _, value in
                        LaunchAtLogin.setEnabled(value)
                        launchAtLoginStored = value
                    }
            }
            divider
            row {
                Text("Summon Copy Drawer")
                Spacer()
                Text("⇧ ⌘ C")
                    .font(.system(size: 12, design: .monospaced))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(
                        RoundedRectangle(cornerRadius: 6)
                            .fill(Color.primary.opacity(0.06))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 6)
                            .stroke(Color.primary.opacity(0.15))
                    )
            }
        }
    }

    private var ignoredCard: some View {
        card("Ignored apps") {
            HStack(spacing: 8) {
                TextField("Bundle ID or app name", text: $newIgnoredApp)
                    .textFieldStyle(.roundedBorder)
                    .onSubmit(addIgnoredApp)
                Button("Add", action: addIgnoredApp)
                    .disabled(trimmedNewApp.isEmpty)
            }
            .padding(.vertical, 10)
            ForEach(ignoredApps, id: \.self) { app in
                divider
                row {
                    Text(app)
                    Spacer()
                    Button {
                        ignoredApps.removeAll { $0 == app }
                        store.ignoredApps = ignoredApps
                    } label: {
                        Image(systemName: "minus.circle")
                            .foregroundColor(.secondary)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Remove \(app)")
                }
            }
            divider
            note("Copies from these apps are never stored.")
        }
    }

    private var privacyCard: some View {
        card("Privacy") {
            row {
                Text("Accessibility (auto-paste)")
                Spacer()
                if accessibilityGranted {
                    pill("Granted", fg: Color(red: 0.05, green: 0.42, blue: 0.17),
                         bg: Color(red: 0.87, green: 0.96, blue: 0.9))
                } else {
                    pill("Not granted", fg: Color(red: 0.42, green: 0.25, blue: 0),
                         bg: Color(red: 1, green: 0.95, blue: 0.87))
                    Button("Request…") {
                        _ = PasteboardService.shared.requestAccessibilityIfNeeded()
                    }
                }
            }
            divider
            row {
                Text("Auto-delete detected secrets")
                Spacer()
                Picker("", selection: $secretExpirySeconds) {
                    Text("Off").tag(0.0)
                    Text("1 minute").tag(60.0)
                    Text("5 minutes").tag(5 * 60.0)
                    Text("15 minutes").tag(15 * 60.0)
                    Text("1 hour").tag(60 * 60.0)
                }
                .labelsHidden()
                .frame(maxWidth: 140)
            }
            note("Known tokens and private keys are masked in the list. When a time is set, unpinned secrets are deleted after it. Pin or choose Keep to retain one. Concealed copies from password managers are never stored.")
            divider
            if FocusFilterState.pauseCapture {
                divider
                note("Clipboard capture is paused by a Focus filter. It resumes when that Focus ends.")
            }
            divider
            row {
                Text("Strip tracking parameters from copied links")
                Spacer()
                Toggle("", isOn: $stripTrackers)
                    .labelsHidden()
                    .toggleStyle(.switch)
            }
            if stripTrackers {
                divider
                row {
                    Text("Also update the system clipboard")
                    Spacer()
                    Toggle("", isOn: $rewritePasteboardOnClean)
                        .labelsHidden()
                        .toggleStyle(.switch)
                }
            }
            note("Removes known campaign and click-id parameters (for example utm_ and fbclid) from http(s) links. Other query items are kept. Off for the system clipboard unless you turn that on.")
            divider
            row {
                Text("Encrypt history on this Mac")
                Spacer()
                Toggle("", isOn: Binding(
                    get: { store.isEncrypted && !store.isLocked },
                    set: { newValue in
                        Task { _ = await store.setEncryptionEnabled(newValue) }
                    }
                ))
                .labelsHidden()
                .toggleStyle(.switch)
                .disabled(store.isLocked && store.isEncrypted)
            }
            note("Uses a key stored in the Keychain on this Mac and asks for Touch ID or your Mac password to unlock. If authentication is cancelled, history is left as it was.")
            if store.isLocked {
                row {
                    Text("History is locked")
                    Spacer()
                    Button("Unlock…") { Task { await store.unlock() } }
                }
            }
            divider
            row {
                Text("Show history in Spotlight")
                Spacer()
                Toggle("", isOn: $spotlightIndexing)
                    .labelsHidden()
                    .toggleStyle(.switch)
                    .onChange(of: spotlightIndexing) { _, value in
                        SpotlightIndex.isEnabled = value
                    }
                    .disabled(!ProcessInfo.processInfo.isOperatingSystemAtLeast(
                        OperatingSystemVersion(majorVersion: 15, minorVersion: 0, patchVersion: 0)
                    ))
            }
            note("Off by default. When on (macOS 15+), opted-in items can appear in Spotlight on this Mac. Nothing is sent to Apple or anyone else.")
            if ClipIntelligence.isSupported {
                divider
                row {
                    Text("Summarize new clips on this Mac")
                    Spacer()
                    Toggle("", isOn: Binding(
                        get: { ClipIntelligence.isEnabled },
                        set: { ClipIntelligence.isEnabled = $0 }
                    ))
                    .labelsHidden()
                    .toggleStyle(.switch)
                }
                note("Uses Apple Intelligence on this Mac only, when the device supports it. Off by default.")
            }
            divider
            note("Everything stays on this Mac. No network, no analytics, no sync. Concealed and transient copies from password managers are ignored automatically.")
        }
    }

    private var clearCard: some View {
        card(nil) {
            row {
                Text("Clear history")
                + Text(" (keeps pinned)").foregroundColor(.secondary)
                Spacer()
                Button("Clear…") { confirmClear = true }
                    .foregroundColor(Color(red: 0.7, green: 0.15, blue: 0.12))
            }
        }
    }

    // MARK: - Building blocks


    private var pasteRulesCard: some View {
        card("Paste rules") {
            HStack(spacing: 8) {
                TextField("Bundle ID or app name", text: $newRuleApp)
                    .textFieldStyle(.roundedBorder)
                Picker("", selection: $newRuleAction) {
                    ForEach(PasteRuleAction.allCases) { action in
                        Text(action.displayName).tag(action)
                    }
                }
                .labelsHidden()
                .frame(maxWidth: 180)
                Button("Add") { addPasteRule() }
                    .disabled(newRuleApp.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
            .padding(.vertical, 10)
            ForEach(pasteRules) { rule in
                divider
                row {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(rule.appToken)
                        Text(rule.action.displayName)
                            .font(.system(size: 11.5))
                            .foregroundColor(.secondary)
                    }
                    Spacer()
                    Button {
                        pasteRules.removeAll { $0.id == rule.id }
                        PasteRules.save(pasteRules)
                    } label: {
                        Image(systemName: "minus.circle")
                            .foregroundColor(.secondary)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Remove rule for \(rule.appToken)")
                }
            }
            divider
            note("Applied when pasting into the remembered destination app (the app that was frontmost when you opened Copy Drawer). Default keeps current behaviour.")
        }
    }

    private func addPasteRule() {
        let token = newRuleApp.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !token.isEmpty else { return }
        if let index = pasteRules.firstIndex(where: { $0.appToken.caseInsensitiveCompare(token) == .orderedSame }) {
            pasteRules[index].action = newRuleAction
        } else {
            pasteRules.append(PasteRule(appToken: token, action: newRuleAction))
        }
        PasteRules.save(pasteRules)
        newRuleApp = ""
    }

    private var trimmedNewApp: String {
        newIgnoredApp.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func addIgnoredApp() {
        let value = trimmedNewApp
        guard !value.isEmpty, !ignoredApps.contains(value) else { return }
        ignoredApps.append(value)
        store.ignoredApps = ignoredApps
        newIgnoredApp = ""
    }

    private func card<Content: View>(_ title: String?, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            if let title {
                Text(title)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(.secondary)
                    .padding(.horizontal, 4)
            }
            VStack(alignment: .leading, spacing: 0, content: content)
                .padding(.horizontal, 14)
                .frame(maxWidth: .infinity, alignment: .leading)
                .copyDrawerSurface(cornerRadius: 10)
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .stroke(Color.primary.opacity(0.1))
                )
        }
    }

    private func row<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        HStack(spacing: 10, content: content)
            .font(.system(size: 13))
            .frame(minHeight: 42)
    }

    private var divider: some View {
        Divider().opacity(0.6)
    }

    private func note(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 11.5))
            .foregroundColor(.secondary)
            .fixedSize(horizontal: false, vertical: true)
            .textSelection(.enabled)
            .padding(.vertical, 9)
    }

    private func pill(_ text: String, fg: Color, bg: Color) -> some View {
        Text(text)
            .font(.system(size: 11.5, weight: .semibold))
            .foregroundColor(fg)
            .padding(.horizontal, 9)
            .padding(.vertical, 3)
            .background(Capsule().fill(bg))
    }
}
