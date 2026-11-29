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
        sourceAppName: String? = nil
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
    }

    /// One-line preview used by the row and by fuzzy search.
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
