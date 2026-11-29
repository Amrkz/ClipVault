import AppKit
import Foundation

/// Jump back to the source of a clip using only pasteboard metadata
/// captured at copy time: the frontmost app's bundle ID, and any http(s)
/// URL that was already on the pasteboard. No Accessibility, and no
/// reading of other apps' documents or file URLs.
enum SourceJump {

    static func pageURL(from item: ClipboardItem) -> URL? {
        guard let raw = item.sourceURL?.trimmingCharacters(in: .whitespacesAndNewlines),
              let url = URL(string: raw),
              let scheme = url.scheme?.lowercased(),
              scheme == "http" || scheme == "https" else { return nil }
        return url
    }

    static func canJump(to item: ClipboardItem) -> Bool {
        if pageURL(from: item) != nil { return true }
        if let id = item.sourceAppBundleID, !id.isEmpty, id != "com.amrkz.copydrawer" {
            return true
        }
        return false
    }

    static func jumpTitle(for item: ClipboardItem) -> String {
        if pageURL(from: item) != nil { return "Open Copied Link" }
        if let name = item.sourceAppName, !name.isEmpty { return "Switch to \(name)" }
        return "Switch to Source App"
    }

    @discardableResult
    static func jump(to item: ClipboardItem) -> Bool {
        var did = false
        if let url = pageURL(from: item) {
            did = NSWorkspace.shared.open(url) || did
        }
        if let bundle = item.sourceAppBundleID, !bundle.isEmpty, bundle != "com.amrkz.copydrawer" {
            let config = NSWorkspace.OpenConfiguration()
            config.activates = true
            if let appURL = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundle) {
                NSWorkspace.shared.openApplication(at: appURL, configuration: config) { _, _ in }
                did = true
            } else {
                let running = NSWorkspace.shared.runningApplications.first { $0.bundleIdentifier == bundle }
                did = running?.activate() ?? did
            }
        }
        return did
    }
}
