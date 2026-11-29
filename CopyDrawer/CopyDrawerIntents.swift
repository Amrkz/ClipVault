import AppIntents
import AppKit
import CoreSpotlight
import Foundation

extension Notification.Name {
    /// Posted by the Open intent so the menu-bar popover can be shown.
    static let copyDrawerSummon = Notification.Name("copyDrawerSummon")
}

// MARK: - Entity

struct ClipboardItemEntity: AppEntity, Identifiable, Hashable {
    static var typeDisplayRepresentation = TypeDisplayRepresentation(name: "Clipboard Item")
    static var defaultQuery = ClipboardItemEntityQuery()

    var id: UUID
    var title: String
    var createdAt: Date
    var sourceAppName: String?

    init(id: UUID, title: String, createdAt: Date, sourceAppName: String?) {
        self.id = id
        self.title = title
        self.createdAt = createdAt
        self.sourceAppName = sourceAppName
    }

    init(_ item: ClipboardItem) {
        self.init(
            id: item.id,
            title: String(item.displayPreview.prefix(200)),
            createdAt: item.createdAt,
            sourceAppName: item.sourceAppName
        )
    }

    var displayRepresentation: DisplayRepresentation {
        if let sourceAppName, !sourceAppName.isEmpty {
            return DisplayRepresentation(title: "\(title)", subtitle: "\(sourceAppName)")
        }
        return DisplayRepresentation(title: "\(title)")
    }
}

@available(macOS 15.0, *)
extension ClipboardItemEntity: IndexedEntity {
    var attributeSet: CSSearchableItemAttributeSet {
        let set = CSSearchableItemAttributeSet(contentType: .text)
        set.title = title
        set.displayName = title
        if let sourceAppName, !sourceAppName.isEmpty {
            set.contentDescription = "\(sourceAppName): \(title)"
            set.keywords = [sourceAppName]
        } else {
            set.contentDescription = title
        }
        set.relatedUniqueIdentifier = id.uuidString
        return set
    }

    @available(macOS 15.4, *)
    var hideInSpotlight: Bool { false }
}

struct ClipboardItemEntityQuery: EntityQuery {
    func entities(for identifiers: [UUID]) async throws -> [ClipboardItemEntity] {
        let wanted = Set(identifiers)
        return await MainActor.run {
            HistoryStore.shared.items
                .filter { wanted.contains($0.id) }
                .map(ClipboardItemEntity.init)
        }
    }

    func suggestedEntities() async throws -> [ClipboardItemEntity] {
        await MainActor.run {
            HistoryStore.shared.items.prefix(20).map(ClipboardItemEntity.init)
        }
    }

    func entities(matching string: String) async throws -> [ClipboardItemEntity] {
        await MainActor.run {
            HistoryStore.shared.filtered(query: string)
                .prefix(20)
                .map(ClipboardItemEntity.init)
        }
    }
}

// MARK: - Spotlight sync (macOS 15+)

enum SpotlightIndex {
    static let enabledKey = "spotlightIndexingEnabled"

    static var isEnabled: Bool {
        get { UserDefaults.standard.bool(forKey: enabledKey) }
        set {
            UserDefaults.standard.set(newValue, forKey: enabledKey)
            Task { await sync() }
        }
    }

    @MainActor
    static func sync() async {
        guard #available(macOS 15.0, *) else { return }
        do {
            if isEnabled {
                let entities = HistoryStore.shared.items.filter { !$0.isSecret }.map(ClipboardItemEntity.init)
                try await CSSearchableIndex.default().indexAppEntities(entities)
            } else {
                try await CSSearchableIndex.default().deleteAllSearchableItems()
            }
        } catch {
            NSLog("Copy Drawer: Spotlight index failed: \(error)")
        }
    }
}

// MARK: - Intents

struct OpenCopyDrawerIntent: AppIntent {
    static var title: LocalizedStringResource = "Open Copy Drawer"
    static var description: IntentDescription? = IntentDescription("Shows the Copy Drawer history popover.")
    static var openAppWhenRun: Bool = true

    func perform() async throws -> some IntentResult {
        await MainActor.run {
            NotificationCenter.default.post(name: .copyDrawerSummon, object: nil)
        }
        return .result()
    }
}

struct SearchClipboardIntent: AppIntent {
    static var title: LocalizedStringResource = "Search Copy Drawer"
    static var description: IntentDescription? = IntentDescription("Finds items in Copy Drawer history.")
    static var openAppWhenRun: Bool = true

    @Parameter(title: "Search text")
    var query: String

    func perform() async throws -> some IntentResult & ReturnsValue<[ClipboardItemEntity]> {
        let hits = await MainActor.run {
            HistoryStore.shared.filtered(query: query)
                .prefix(10)
                .map(ClipboardItemEntity.init)
        }
        return .result(value: Array(hits))
    }
}

struct GetLatestClipIntent: AppIntent {
    static var title: LocalizedStringResource = "Get Latest Clip"
    static var description: IntentDescription? = IntentDescription("Returns the most recent item in Copy Drawer history.")

    func perform() async throws -> some IntentResult & ReturnsValue<ClipboardItemEntity?> {
        let first = await MainActor.run {
            HistoryStore.shared.items.first.map(ClipboardItemEntity.init)
        }
        return .result(value: first)
    }
}

struct CopyClipToPasteboardIntent: AppIntent {
    static var title: LocalizedStringResource = "Copy Item to Clipboard"
    static var description: IntentDescription? = IntentDescription("Places a history item back on the system clipboard.")
    static var openAppWhenRun: Bool = true

    @Parameter(title: "Item")
    var item: ClipboardItemEntity

    func perform() async throws -> some IntentResult {
        await MainActor.run {
            guard let stored = HistoryStore.shared.items.first(where: { $0.id == item.id }) else { return }
            ClipboardMonitor.active?.pauseBriefly()
            PasteboardService.shared.writeToPasteboard(stored)
        }
        return .result()
    }
}

struct ClearUnpinnedHistoryIntent: AppIntent {
    static var title: LocalizedStringResource = "Clear Unpinned History"
    static var description: IntentDescription? = IntentDescription("Deletes unpinned Copy Drawer items. Pinned items are kept.")
    static var openAppWhenRun: Bool = true

    func perform() async throws -> some IntentResult {
        await MainActor.run { HistoryStore.shared.clearUnpinned() }
        return .result()
    }
}

// MARK: - App Shortcuts (Spotlight / Siri on macOS 14+; richer on macOS 26)

struct CopyDrawerShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: OpenCopyDrawerIntent(),
            phrases: [
                "Open \(.applicationName)",
                "Show \(.applicationName) history"
            ],
            shortTitle: "Open History",
            systemImageName: "doc.on.clipboard"
        )
        AppShortcut(
            intent: SearchClipboardIntent(),
            phrases: [
                "Search \(.applicationName)"
            ],
            shortTitle: "Search History",
            systemImageName: "magnifyingglass"
        )
        AppShortcut(
            intent: GetLatestClipIntent(),
            phrases: [
                "Get the latest \(.applicationName) clip"
            ],
            shortTitle: "Latest Clip",
            systemImageName: "clock"
        )
    }
}
