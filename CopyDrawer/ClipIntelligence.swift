import Foundation

/// On-device language-model helpers. The Foundation Models framework
/// and its APIs exist only in the macOS 26 SDK (newer than Xcode 16.4),
/// and even then only on Apple Intelligence hardware. Everything here
/// is optional and fails closed to "unavailable".
enum ClipIntelligence {
    /// UserDefaults key — only honored when the runtime actually supports the model.
    static let enabledKey = "intelligenceEnabled"

    static var isEnabled: Bool {
        get { UserDefaults.standard.bool(forKey: enabledKey) }
        set { UserDefaults.standard.set(newValue, forKey: enabledKey) }
    }

    /// False on Xcode 16.4 / macOS 15 and on Macs without Apple Intelligence.
    static var isSupported: Bool {
        #if compiler(>=6.2)
        if #available(macOS 26.0, *) {
            return ClipIntelligenceRuntime.isModelAvailable
        }
        #endif
        return false
    }

    /// Returns a short on-device summary, or nil if unsupported, disabled, or failed.
    static func summarize(_ text: String) async -> String? {
        #if compiler(>=6.2)
        if #available(macOS 26.0, *), isEnabled {
            return await ClipIntelligenceRuntime.summarize(text)
        }
        #endif
        return nil
    }
}

#if compiler(>=6.2)
import FoundationModels

@available(macOS 26.0, *)
enum ClipIntelligenceRuntime {
    static var isModelAvailable: Bool {
        // SystemLanguageModel.default.availability is the documented check.
        // Keep this narrow so a missing model is never a crash.
        switch SystemLanguageModel.default.availability {
        case .available:
            return true
        default:
            return false
        }
    }

    static func summarize(_ text: String) async -> String? {
        guard isModelAvailable else { return nil }
        let clipped = String(text.prefix(4000))
        guard !clipped.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        do {
            let session = LanguageModelSession()
            let response = try await session.respond(to: "In one short sentence, summarize this clipboard text. Do not add facts. Text:\n\(clipped)")
            let out = response.content.trimmingCharacters(in: .whitespacesAndNewlines)
            return out.isEmpty ? nil : out
        } catch {
            NSLog("Copy Drawer: on-device summary failed: \(error)")
            return nil
        }
    }
}
#endif
