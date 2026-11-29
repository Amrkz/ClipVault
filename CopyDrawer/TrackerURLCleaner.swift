import Foundation

/// Strips known tracker query parameters from http(s) URLs in a string.
/// Uses a denylist only — unknown parameters, including things like `id`
/// and `ref`, are left alone.
enum TrackerURLCleaner {

    static let enabledKey = "stripTrackerParameters"
    static let rewritePasteboardKey = "rewritePasteboardOnClean"

    /// Default on: this is a local privacy cleanup.
    static var isEnabled: Bool {
        get {
            let d = UserDefaults.standard
            if d.object(forKey: enabledKey) == nil { return true }
            return d.bool(forKey: enabledKey)
        }
        set { UserDefaults.standard.set(newValue, forKey: enabledKey) }
    }

    /// When true, also replace the system pasteboard with the cleaned text.
    /// Default off, so the user's clipboard is not rewritten behind them.
    static var rewritePasteboard: Bool {
        get { UserDefaults.standard.bool(forKey: rewritePasteboardKey) }
        set { UserDefaults.standard.set(newValue, forKey: rewritePasteboardKey) }
    }

    /// Parameter names (case-insensitive) and prefixes ending in `*`.
    static let denylist: [String] = [
        "utm_*", "mtm_*", "pk_*", "piwik_*", "hsa_*",
        "fbclid", "gclid", "gclsrc", "dclid", "gbraid", "wbraid",
        "msclkid", "mc_eid", "mc_cid", "igshid", "igsh", "yclid",
        "twclid", "ttclid", "li_fat_id", "s_kwcid",
        "_hsenc", "_hsmi", "mkt_tok", "vero_id", "wickedid",
        "epik", "_openstat", "scid", "sscid", "rdt_cid",
        "gad_source", "gad_campaignid", "fb_action_ids",
        "fb_action_types", "action_object_map", "action_type_map",
        "action_ref_map", "ncid", "cmpid"
    ]

    /// Returns the original string when nothing changes.
    static func clean(_ text: String) -> String {
        guard !text.isEmpty else { return text }
        let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue)
        let range = NSRange(text.startIndex..<text.endIndex, in: text)
        let matches = detector?.matches(in: text, options: [], range: range) ?? []
        guard !matches.isEmpty else { return text }

        var result = text
        // Replace from the end so earlier ranges stay valid.
        for match in matches.reversed() {
            guard let r = Range(match.range, in: result) else { continue }
            let raw = String(result[r])
            if let cleaned = cleanURL(raw), cleaned != raw {
                result.replaceSubrange(r, with: cleaned)
            }
        }
        return result
    }

    static func cleanURL(_ raw: String) -> String? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: trimmed),
              let scheme = url.scheme?.lowercased(),
              scheme == "http" || scheme == "https",
              var components = URLComponents(url: url, resolvingAgainstBaseURL: false) else {
            return nil
        }
        guard let items = components.queryItems, !items.isEmpty else { return trimmed }
        let kept = items.filter { item in !isTracker(item.name) }
        if kept.count == items.count { return trimmed }
        components.queryItems = kept.isEmpty ? nil : kept
        // URLComponents can emit a trailing `?` when queryItems is nil and
        // the original had a query; percent-encoding stays as in the input.
        return components.string ?? trimmed
    }

    static func isTracker(_ name: String) -> Bool {
        let lower = name.lowercased()
        for pattern in denylist {
            if pattern.hasSuffix("*") {
                let prefix = String(pattern.dropLast())
                if lower.hasPrefix(prefix) { return true }
            } else if lower == pattern {
                return true
            }
        }
        return false
    }
}
