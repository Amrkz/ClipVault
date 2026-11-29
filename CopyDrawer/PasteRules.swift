import AppKit
import Foundation

enum PasteRuleAction: String, Codable, CaseIterable, Identifiable {
    case defaultPaste
    case plainText
    case copyOnly

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .defaultPaste: return "Default"
        case .plainText: return "Always plain text"
        case .copyOnly: return "Copy only (no auto-paste)"
        }
    }
}

struct PasteRule: Codable, Identifiable, Equatable {
    var id: UUID
    /// Bundle identifier or app name; compared case-insensitively.
    var appToken: String
    var action: PasteRuleAction

    init(id: UUID = UUID(), appToken: String, action: PasteRuleAction) {
        self.id = id
        self.appToken = appToken
        self.action = action
    }
}

enum PasteRules {
    static let storageKey = "pasteRules"
    static let rememberedBundleKey = "rememberedPasteDestination"
    static let rememberedNameKey = "rememberedPasteDestinationName"

    static func all() -> [PasteRule] {
        guard let data = UserDefaults.standard.data(forKey: storageKey) else { return [] }
        return (try? JSONDecoder().decode([PasteRule].self, from: data)) ?? []
    }

    static func save(_ rules: [PasteRule]) {
        if let data = try? JSONEncoder().encode(rules) {
            UserDefaults.standard.set(data, forKey: storageKey)
        }
    }

    /// Call just before Copy Drawer becomes frontmost, so paste rules
    /// can apply to the app the user was actually in.
    static func rememberDestination() {
        let app = NSWorkspace.shared.frontmostApplication
        let bundle = app?.bundleIdentifier ?? ""
        let name = app?.localizedName ?? ""
        // Don't remember ourselves — the previous destination stays.
        if bundle == "com.amrkz.copydrawer" { return }
        UserDefaults.standard.set(bundle, forKey: rememberedBundleKey)
        UserDefaults.standard.set(name, forKey: rememberedNameKey)
    }

    static func rememberedBundleID() -> String {
        UserDefaults.standard.string(forKey: rememberedBundleKey) ?? ""
    }

    static func rememberedName() -> String {
        UserDefaults.standard.string(forKey: rememberedNameKey) ?? ""
    }

    static func action(forBundleID bundleID: String, name: String) -> PasteRuleAction {
        action(in: all(), bundleID: bundleID, name: name)
    }

    /// Pure matcher used by the harness.
    static func action(in rules: [PasteRule], bundleID: String, name: String) -> PasteRuleAction {
        let bundle = bundleID.trimmingCharacters(in: .whitespacesAndNewlines)
        let appName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        for rule in rules {
            let token = rule.appToken.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !token.isEmpty else { continue }
            if !bundle.isEmpty, bundle.caseInsensitiveCompare(token) == .orderedSame {
                return rule.action
            }
            if !appName.isEmpty, appName.caseInsensitiveCompare(token) == .orderedSame {
                return rule.action
            }
        }
        return .defaultPaste
    }

    static func actionForRememberedDestination() -> PasteRuleAction {
        action(forBundleID: rememberedBundleID(), name: rememberedName())
    }
}
