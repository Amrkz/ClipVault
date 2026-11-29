import Foundation

/// One entry in the clipboard history.
enum ClipboardItemType: String, Codable, CaseIterable {
    case text
    case richText
    case image
    case files

    var displayName: String {
        switch self {
        case .text: return "Text"
        case .richText: return "Rich Text"
        case .image: return "Image"
        case .files: return "Files"
        }
    }

    /// SF Symbol used in the list row.
    var systemImage: String {
        switch self {
        case .text: return "doc.text"
        case .richText: return "doc.richtext"
        case .image: return "photo"
        case .files: return "folder"
        }
    }
}

struct ClipboardItem: Codable, Identifiable, Hashable {
    var id: UUID
    var createdAt: Date
    var type: ClipboardItemType
    /// Plain-text representation (always present for text / rich text, and a
    /// human-readable summary for images and files).
    var text: String
    /// Original RTF data, if the item was rich text. Stored base64 in JSON.
    var rtfData: Data?
    /// File name (relative to the images folder) for image items.
    var imageFileName: String?
    /// File paths for file items.
    var fileURLs: [String]
    var pinned: Bool
    /// Bundle ID of the app that was frontmost when the copy happened.
    var sourceAppBundleID: String?
    var sourceAppName: String?
    /// True when `SecretDetector` flagged the text at capture time.
    var isSecret: Bool
    /// When set, unpinned secrets are deleted at this time. Pins never expire.
    var expiresAt: Date?
    /// http(s) URL that was already on the pasteboard at capture. Never a file URL.
    var sourceURL: String?

    init(
        id: UUID = UUID(),
        createdAt: Date = Date(),
        type: ClipboardItemType,
        text: String,
        rtfData: Data? = nil,
        imageFileName: String? = nil,
        fileURLs: [String] = [],
        pinned: Bool = false,
        sourceAppBundleID: String? = nil,
        sourceAppName: String? = nil,
        isSecret: Bool = false,
        expiresAt: Date? = nil,
        sourceURL: String? = nil
    ) {
        self.id = id
        self.createdAt = createdAt
        self.type = type
        self.text = text
        self.rtfData = rtfData
        self.imageFileName = imageFileName
        self.fileURLs = fileURLs
        self.pinned = pinned
        self.sourceAppBundleID = sourceAppBundleID
        self.sourceAppName = sourceAppName
        self.isSecret = isSecret
        self.expiresAt = expiresAt
        self.sourceURL = sourceURL
    }

    enum CodingKeys: String, CodingKey {
        case id, createdAt, type, text, rtfData, imageFileName, fileURLs
        case pinned, sourceAppBundleID, sourceAppName, isSecret, expiresAt, sourceURL
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        createdAt = try c.decode(Date.self, forKey: .createdAt)
        type = try c.decode(ClipboardItemType.self, forKey: .type)
        text = try c.decode(String.self, forKey: .text)
        rtfData = try c.decodeIfPresent(Data.self, forKey: .rtfData)
        imageFileName = try c.decodeIfPresent(String.self, forKey: .imageFileName)
        fileURLs = try c.decodeIfPresent([String].self, forKey: .fileURLs) ?? []
        pinned = try c.decodeIfPresent(Bool.self, forKey: .pinned) ?? false
        sourceAppBundleID = try c.decodeIfPresent(String.self, forKey: .sourceAppBundleID)
        sourceAppName = try c.decodeIfPresent(String.self, forKey: .sourceAppName)
        isSecret = try c.decodeIfPresent(Bool.self, forKey: .isSecret) ?? false
        expiresAt = try c.decodeIfPresent(Date.self, forKey: .expiresAt)
        sourceURL = try c.decodeIfPresent(String.self, forKey: .sourceURL)
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id)
        try c.encode(createdAt, forKey: .createdAt)
        try c.encode(type, forKey: .type)
        try c.encode(text, forKey: .text)
        try c.encodeIfPresent(rtfData, forKey: .rtfData)
        try c.encodeIfPresent(imageFileName, forKey: .imageFileName)
        try c.encode(fileURLs, forKey: .fileURLs)
        try c.encode(pinned, forKey: .pinned)
        try c.encodeIfPresent(sourceAppBundleID, forKey: .sourceAppBundleID)
        try c.encodeIfPresent(sourceAppName, forKey: .sourceAppName)
        try c.encode(isSecret, forKey: .isSecret)
        try c.encodeIfPresent(expiresAt, forKey: .expiresAt)
        try c.encodeIfPresent(sourceURL, forKey: .sourceURL)
    }

    /// One-line preview used by the row (masked when the item is a secret).
    var displayPreview: String {
        if isSecret { return SecretDetector.maskedPreview(text) }
        return previewText
    }

    /// One-line preview used by search. Secrets still search the real text
    /// in-app only; the UI and Shortcuts show `displayPreview`.
    var previewText: String {
        let single = text
            .replacingOccurrences(of: "\n", with: " ")
            .replacingOccurrences(of: "\t", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return single.isEmpty ? type.displayName : single
    }

    var shortTime: String {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm"
        return formatter.string(from: createdAt)
    }

    var shortDate: String {
        if Calendar.current.isDateInToday(createdAt) { return shortTime }
        let formatter = DateFormatter()
        formatter.dateFormat = "d MMM HH:mm"
        return formatter.string(from: createdAt)
    }

    /// Search match. Uses `SearchNormalizer` so Arabic tashkeet / alef forms
    /// and Latin diacritics do not block a hit, then falls back to an
    /// in-order fuzzy match on the normalized strings. Empty query matches all.
    func matches(query: String) -> Bool {
        let q = SearchNormalizer.normalize(query)
        guard !q.isEmpty else { return true }
        let haystack = SearchNormalizer.normalize(previewText)
        if haystack.contains(q) { return true }
        let source = SearchNormalizer.normalize(sourceAppName ?? "")
        if !source.isEmpty, source.contains(q) { return true }
        var hayIndex = haystack.startIndex
        for ch in q {
            guard let found = haystack[hayIndex...].firstIndex(of: ch) else { return false }
            hayIndex = haystack.index(after: found)
        }
        return true
    }

    /// Deduplication key: consecutive duplicates are dropped by the monitor.
    var dedupKey: String {
        switch type {
        case .text, .richText:
            return "text:\(text)"
        case .image:
            return "image:\(imageFileName ?? "")"
        case .files:
            return "files:\(fileURLs.joined(separator: "|"))"
        }
    }
}
