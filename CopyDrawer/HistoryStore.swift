import AppKit
import Foundation

/// Local-only history store.
///
/// Storage layout (no network, no analytics, nothing leaves the Mac).
/// `FileManager` Application Support resolves to the App Sandbox container:
///   ~/Library/Containers/com.amrkz.copydrawer/Data/Library/Application Support/CopyDrawer/history.json
///   …/CopyDrawer/images/<uuid>.png
final class HistoryStore: ObservableObject {

    static let shared = HistoryStore()

    @Published private(set) var items: [ClipboardItem] = []
    private var expiryTimer: Timer?

    /// UserDefaults keys — shared with SettingsView.
    static let historyLimitKey = "historyLimit"
    static let ignoredAppsKey = "ignoredApps"
    static let checkIntervalKey = "checkInterval"

    var historyLimit: Int {
        let v = UserDefaults.standard.integer(forKey: Self.historyLimitKey)
        return v == 0 ? 200 : v
    }

    var ignoredApps: [String] {
        get { UserDefaults.standard.stringArray(forKey: Self.ignoredAppsKey) ?? [] }
        set { UserDefaults.standard.set(newValue, forKey: Self.ignoredAppsKey) }
    }

    var supportDirectory: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        return base.appendingPathComponent("CopyDrawer", isDirectory: true)
    }

    var historyFileURL: URL { supportDirectory.appendingPathComponent("history.json") }
    var imagesDirectory: URL { supportDirectory.appendingPathComponent("images", isDirectory: true) }

    private let encoder: JSONEncoder = {
        let e = JSONEncoder()
        e.outputFormatting = [.prettyPrinted, .sortedKeys]
        e.dateEncodingStrategy = .iso8601
        return e
    }()

    private let decoder: JSONDecoder = {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        return d
    }()

    init() {
        load()
        startExpiryTimer()
    }

    // MARK: - Persistence

    func load() {
        do {
            try FileManager.default.createDirectory(at: supportDirectory, withIntermediateDirectories: true)
            try FileManager.default.createDirectory(at: imagesDirectory, withIntermediateDirectories: true)
        } catch {
            NSLog("Copy Drawer: could not create support directory: \(error)")
        }
        guard FileManager.default.fileExists(atPath: historyFileURL.path) else {
            items = []
            return
        }
        do {
            let data = try Data(contentsOf: historyFileURL)
            items = try decoder.decode([ClipboardItem].self, from: data)
                .sorted { $0.createdAt > $1.createdAt }
        } catch {
            NSLog("Copy Drawer: could not load history: \(error)")
            items = []
        }
    }

    func save() {
        do {
            try FileManager.default.createDirectory(at: supportDirectory, withIntermediateDirectories: true)
            let data = try encoder.encode(items)
            try data.write(to: historyFileURL, options: .atomic)
        } catch {
            NSLog("Copy Drawer: could not save history: \(error)")
        }
        Task { await SpotlightIndex.sync() }
    }

    // MARK: - Mutations

    /// Adds an item. Returns false when it is an exact consecutive duplicate.
    @discardableResult
    func add(_ item: ClipboardItem) -> Bool {
        var incoming = item
        if !incoming.isSecret, let _ = SecretDetector.detect(incoming.text) {
            incoming.isSecret = true
            let ttl = SecretDetector.expirySeconds
            if ttl > 0 { incoming.expiresAt = Date().addingTimeInterval(ttl) }
        }
        if let first = items.first, first.dedupKey == incoming.dedupKey {
            return false
        }
        items.insert(incoming, at: 0)
        enforceLimit()
        purgeExpiredSecrets()
        save()
        return true
    }

    func remove(_ item: ClipboardItem) {
        if item.type == .image, let name = item.imageFileName {
            try? FileManager.default.removeItem(at: imagesDirectory.appendingPathComponent(name))
        }
        items.removeAll { $0.id == item.id }
        save()
    }

    func togglePin(_ item: ClipboardItem) {
        guard let index = items.firstIndex(where: { $0.id == item.id }) else { return }
        items[index].pinned.toggle()
        // Pinned items are never auto-deleted.
        if items[index].pinned { items[index].expiresAt = nil }
        save()
    }

    /// Clears the expiry on a secret so it stays (still masked) until deleted by hand.
    func keepSecret(_ item: ClipboardItem) {
        guard let index = items.firstIndex(where: { $0.id == item.id }) else { return }
        items[index].expiresAt = nil
        save()
    }

    func startExpiryTimer() {
        expiryTimer?.invalidate()
        expiryTimer = Timer.scheduledTimer(withTimeInterval: 5, repeats: true) { [weak self] _ in
            self?.purgeExpiredSecrets()
        }
        if let expiryTimer {
            RunLoop.main.add(expiryTimer, forMode: .common)
        }
        purgeExpiredSecrets()
    }

    /// Deletes unpinned secrets whose `expiresAt` has passed. Pinned items are kept.
    @discardableResult
    func purgeExpiredSecrets() -> Int {
        let now = Date()
        let expired = items.filter { item in
            guard item.isSecret, !item.pinned, let end = item.expiresAt else { return false }
            return end <= now
        }
        guard !expired.isEmpty else { return 0 }
        for item in expired {
            if item.type == .image, let name = item.imageFileName {
                try? FileManager.default.removeItem(at: imagesDirectory.appendingPathComponent(name))
            }
        }
        let gone = Set(expired.map(\.id))
        items.removeAll { gone.contains($0.id) }
        save()
        return expired.count
    }

    /// Clears everything except pinned items. Also deletes orphaned images.
    func clearUnpinned() {
        let pinned = items.filter { $0.pinned }
        let removed = items.filter { !$0.pinned }
        for item in removed where item.type == .image {
            if let name = item.imageFileName {
                try? FileManager.default.removeItem(at: imagesDirectory.appendingPathComponent(name))
            }
        }
        items = pinned
        save()
    }

    /// Clears everything, including pinned items.
    func clearAll() {
        for item in items where item.type == .image {
            if let name = item.imageFileName {
                try? FileManager.default.removeItem(at: imagesDirectory.appendingPathComponent(name))
            }
        }
        items = []
        save()
    }

    func enforceLimit() {
        let limit = max(50, min(1000, historyLimit))
        let pinned = items.filter { $0.pinned }
        let unpinned = items.filter { !$0.pinned }
        let keepUnpinned = Array(unpinned.prefix(max(0, limit - pinned.count)))
        items = pinned + keepUnpinned
        items.sort { $0.createdAt > $1.createdAt }
    }

    // MARK: - Images

    /// Saves an NSImage as PNG under the images folder. Returns the file name.
    func saveImage(_ image: NSImage) -> String? {
        guard let tiff = image.tiffRepresentation,
              let bitmap = NSBitmapImageRep(data: tiff),
              let png = bitmap.representation(using: .png, properties: [:]) else {
            return nil
        }
        let name = "\(UUID().uuidString).png"
        do {
            try FileManager.default.createDirectory(at: imagesDirectory, withIntermediateDirectories: true)
            try png.write(to: imagesDirectory.appendingPathComponent(name), options: .atomic)
            return name
        } catch {
            NSLog("Copy Drawer: could not save image: \(error)")
            return nil
        }
    }

    func image(for item: ClipboardItem) -> NSImage? {
        guard let name = item.imageFileName else { return nil }
        return NSImage(contentsOf: imagesDirectory.appendingPathComponent(name))
    }

    // MARK: - Derived lists (used by the popover)

    var pinnedItems: [ClipboardItem] { items.filter { $0.pinned } }
    var unpinnedItems: [ClipboardItem] { items.filter { !$0.pinned } }

    func filtered(query: String) -> [ClipboardItem] {
        guard !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return items }
        return items.filter { $0.matches(query: query) }
    }
}
