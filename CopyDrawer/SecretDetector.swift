import Foundation

/// Conservative, local-only detector for credentials that slipped onto the
/// clipboard as ordinary text (password-manager concealed copies are already
/// ignored by the monitor and never reach this).
enum SecretKind: String, Equatable {
    case privateKey
    case awsAccessKey
    case githubToken
    case slackToken
    case stripeKey
    case jwt
    case googleAPIKey

    var displayName: String {
        switch self {
        case .privateKey: return "Private key"
        case .awsAccessKey: return "AWS access key"
        case .githubToken: return "GitHub token"
        case .slackToken: return "Slack token"
        case .stripeKey: return "Stripe secret key"
        case .jwt: return "JWT"
        case .googleAPIKey: return "Google API key"
        }
    }
}

enum SecretDetector {

    static let expirySecondsKey = "secretExpirySeconds"

    /// 0 = mask only, never auto-delete. Default 15 minutes.
    static var expirySeconds: TimeInterval {
        get {
            let defaults = UserDefaults.standard
            if defaults.object(forKey: expirySecondsKey) == nil { return 15 * 60 }
            return max(0, defaults.double(forKey: expirySecondsKey))
        }
        set { UserDefaults.standard.set(newValue, forKey: expirySecondsKey) }
    }

    static func detect(_ text: String) -> SecretKind? {
        let s = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !s.isEmpty else { return nil }
        if s.contains("-----BEGIN ") && s.contains("PRIVATE KEY-----") { return .privateKey }
        if regex(#"\bAKIA[0-9A-Z]{16}\b"#).firstMatch(in: s, range: full(s)) != nil { return .awsAccessKey }
        if regex(#"\b(ghp|gho|ghu|ghs|ghr)_[A-Za-z0-9]{20,}\b"#).firstMatch(in: s, range: full(s)) != nil { return .githubToken }
        if regex(#"\bgithub_pat_[A-Za-z0-9_]{20,}\b"#).firstMatch(in: s, range: full(s)) != nil { return .githubToken }
        if regex(#"\bxox[baprs]-[A-Za-z0-9-]{10,}\b"#).firstMatch(in: s, range: full(s)) != nil { return .slackToken }
        if regex(#"\b[rs]k_(live|test)_[A-Za-z0-9]{16,}\b"#).firstMatch(in: s, range: full(s)) != nil { return .stripeKey }
        if regex(#"\beyJ[A-Za-z0-9_-]{10,}\.eyJ[A-Za-z0-9_-]{10,}\.[A-Za-z0-9_-]{10,}\b"#).firstMatch(in: s, range: full(s)) != nil { return .jwt }
        if regex(#"\bAIza[0-9A-Za-z\-_]{35}\b"#).firstMatch(in: s, range: full(s)) != nil { return .googleAPIKey }
        return nil
    }

    /// UI / Shortcuts preview. Never includes the secret itself.
    static func maskedPreview(_ text: String, kind: SecretKind? = nil) -> String {
        let label = kind?.displayName ?? detect(text)?.displayName ?? "Secret"
        let count = text.count
        return "••••••••  \(label) · \(count) characters"
    }

    private static func regex(_ pattern: String) -> NSRegularExpression {
        try! NSRegularExpression(pattern: pattern)
    }

    private static func full(_ s: String) -> NSRange {
        NSRange(s.startIndex..<s.endIndex, in: s)
    }
}
