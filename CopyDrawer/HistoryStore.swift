import AppKit
import CryptoKit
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
    /// True when history.json.enc exists and has not been unlocked this session.
    @Published private(set) var isLocked = false
    @Published private(set) var isEncrypted = false
    private var expiryTimer: Timer?
    private var unlockedKey: SymmetricKey?
    /// When false, save() will not write — protects history after a failed load.
    private var persistenceHealthy = true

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
    var encryptedFileURL: URL { supportDirectory.appendingPathComponent(HistoryVault.encryptedFileName) }
    var backupFileURL: URL { supportDirectory.appendingPathComponent(HistoryVault.backupFileName) }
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

        if FileManager.default.fileExists(atPath: encryptedFileURL.path) {
            isEncrypted = true
            isLocked = true
            items = []
            // Stay healthy but locked: save() is a no-op until unlock succeeds.
            persistenceHealthy = true
            return
        }

        isEncrypted = false
        isLocked = false
        guard FileManager.default.fileExists(atPath: historyFileURL.path) else {
            items = []
            persistenceHealthy = true
            return
        }
        do {
            let data = try Data(contentsOf: historyFileURL)
            items = try decoder.decode([ClipboardItem].self, from: data)
                .sorted { $0.createdAt > $1.createdAt }
            persistenceHealthy = true
        } catch {
            NSLog("Copy Drawer: could not load history: \(error)")
            // Do not replace a file we failed to read with an empty save.
            persistenceHealthy = false
        }
    }

    func save() {
        guard persistenceHealthy, !isLocked else { return }
        do {
            try FileManager.default.createDirectory(at: supportDirectory, withIntermediateDirectories: true)
            let data = try encoder.encode(items)
            if isEncrypted {
                guard let key = unlockedKey else { return }
                try HistoryVault.writeEncryptedAtomically(plaintext: data, to: encryptedFileURL, key: key)
            } else {
                try data.write(to: historyFileURL, options: .atomic)
            }
        } catch {
            NSLog("Copy Drawer: could not save history: \(error)")
        }
        Task { await SpotlightIndex.sync() }
    }

    /// Prompt for Touch ID or the Mac password, then decrypt `history.json.enc`.
    /// On failure the encrypted file is left untouched and the list stays locked.
    @discardableResult
    func unlock() async -> Bool {
        guard isEncrypted, isLocked else { return !isLocked }
        switch await HistoryVault.authenticate(reason: "Unlock Copy Drawer history") {
        case .failure(let err):
            NSLog("Copy Drawer: unlock declined or failed: \(err)")
            return false
        case .success:
            break
        }
        do {
            let key = try HistoryVault.loadOrCreateKey()
            let blob = try Data(contentsOf: encryptedFileURL)
            let plain = try HistoryVault.open(blob, key: key)
            let decoded = try decoder.decode([ClipboardItem].self, from: plain)
                .sorted { $0.createdAt > $1.createdAt }
            await MainActor.run {
                self.items = decoded
                self.unlockedKey = key
                self.isLocked = false
                self.persistenceHealthy = true
            }
            return true
        } catch {
            NSLog("Copy Drawer: could not decrypt history: \(error)")
            return false
        }
    }

    /// Enable or disable encryption at rest. Always authenticates first.
    /// Failures leave the previous files in place.
    @discardableResult
    func setEncryptionEnabled(_ enabled: Bool) async -> Bool {
        if enabled == isEncrypted, !isLocked { return true }
        let reason = enabled
            ? "Encrypt Copy Drawer history on this Mac"
            : "Turn off history encryption"
        switch await HistoryVault.authenticate(reason: reason) {
        case .failure(let err):
            NSLog("Copy Drawer: encryption change declined or failed: \(err)")
            return false
        case .success:
            break
        }
        do {
            if isLocked {
                // Need the current items before we can re-encrypt or decrypt.
                let unlocked = await unlockWithoutAuth(using: try HistoryVault.loadOrCreateKey())
                guard unlocked else { return false }
            }
            let data = try encoder.encode(items)
            if enabled {
                let key = try HistoryVault.loadOrCreateKey()
                try HistoryVault.enableEncryption(
                    plaintextURL: historyFileURL,
                    encryptedURL: encryptedFileURL,
                    backupURL: backupFileURL,
                    plaintext: data,
                    key: key
                )
                await MainActor.run {
                    self.unlockedKey = key
                    self.isEncrypted = true
                    self.isLocked = false
                    self.persistenceHealthy = true
                }
            } else {
                try HistoryVault.disableEncryption(
                    plaintextURL: historyFileURL,
                    encryptedURL: encryptedFileURL,
                    plaintext: data
                )
                await MainActor.run {
                    self.unlockedKey = nil
                    self.isEncrypted = false
                    self.isLocked = false
                    self.persistenceHealthy = true
                }
            }
            return true
        } catch {
            NSLog("Copy Drawer: could not change encryption: \(error)")
            return false
        }
    }

    private func unlockWithoutAuth(using key: SymmetricKey) async -> Bool {
        do {
            let blob = try Data(contentsOf: encryptedFileURL)
            let plain = try HistoryVault.open(blob, key: key)
            let decoded = try decoder.decode([ClipboardItem].self, from: plain)
                .sorted { $0.createdAt > $1.createdAt }
            await MainActor.run {
                self.items = decoded
                self.unlockedKey = key
                self.isLocked = false
                self.persistenceHealthy = true
            }
            return true
        } catch {
            NSLog("Copy Drawer: decrypt failed: \(error)")
            return false
        }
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
