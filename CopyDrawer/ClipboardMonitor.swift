import AppKit
import Foundation

/// Polls the general pasteboard and records new copies.
///
/// Behaviour notes:
/// - Default check interval 0.5 s, configurable 0.1–1.0 s in Settings.
/// - Concealed / transient entries are ignored — this is how password
///   managers (1Password, Bitwarden, Apple Passwords) are kept out of
///   history. When such an app clears its own copy, nothing was stored.
/// - Copies from apps on the per-app ignore list are ignored.
/// - Consecutive duplicates are not stored twice.
final class ClipboardMonitor {

    static let concealedType = NSPasteboard.PasteboardType("org.nspasteboard.ConcealedType")
    static let transientType = NSPasteboard.PasteboardType("org.nspasteboard.TransientType")

    private let store: HistoryStore
    private var timer: Timer?
    private var lastChangeCount: Int = 0
    private var isPaused = false

    /// The running monitor, so App Intents can pause it around a paste.
    static weak var active: ClipboardMonitor?

    init(store: HistoryStore = .shared) {
        self.store = store
        lastChangeCount = NSPasteboard.general.changeCount
        ClipboardMonitor.active = self
    }

    // MARK: - Start / stop

    func start() {
        stop()
        let interval = checkInterval()
        timer = Timer.scheduledTimer(withTimeInterval: interval, repeats: true) { [weak self] _ in
            self?.checkPasteboard()
        }
        // Keep the timer firing while the popover / menus are open.
        if let timer = timer {
            RunLoop.main.add(timer, forMode: .common)
        }
    }

    func stop() {
        timer?.invalidate()
        timer = nil
    }

    /// Re-reads the interval from UserDefaults (called after Settings change).
    func restart() {
        start()
    }

    func checkInterval() -> TimeInterval {
        let raw = UserDefaults.standard.double(forKey: HistoryStore.checkIntervalKey)
        guard raw > 0 else { return 0.5 }
        return min(1.0, max(0.1, raw))
    }

    /// While the app itself writes to the pasteboard (on paste), do not
    /// re-record that same item. Callers set this around a paste.
    func pauseBriefly() {
        isPaused = true
        lastChangeCount = NSPasteboard.general.changeCount
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { [weak self] in
            self?.isPaused = false
            self?.lastChangeCount = NSPasteboard.general.changeCount
        }
    }

    // MARK: - Poll

    func checkPasteboard() {
        let pb = NSPasteboard.general
        guard !isPaused else { return }
        guard !FocusFilterState.pauseCapture else { return }
        guard pb.changeCount != lastChangeCount else { return }
        lastChangeCount = pb.changeCount

        // Privacy: concealed / transient copies are never stored.
        if let types = pb.types,
           types.contains(Self.concealedType) || types.contains(Self.transientType) {
            return
        }

        // Per-app ignore list.
        let frontmost = NSWorkspace.shared.frontmostApplication
        let bundleID = frontmost?.bundleIdentifier ?? ""
        let appName = frontmost?.localizedName ?? ""
        let ignored = store.ignoredApps
        if !bundleID.isEmpty && ignored.contains(bundleID) { return }
        if !appName.isEmpty && ignored.contains(appName) { return }

        guard var item = readCurrentItem(sourceAppBundleID: bundleID, sourceAppName: appName) else { return }
        applyTrackerCleanup(&item)
        store.add(item)
    }

    // MARK: - Reading the current pasteboard contents

    private func readCurrentItem(sourceAppBundleID: String?, sourceAppName: String?) -> ClipboardItem? {
        let pb = NSPasteboard.general
        guard let types = pb.types, !types.isEmpty else { return nil }
        let sourceURL = Self.pasteboardHTTPURL(from: pb)

        // Files first: a file copy also carries a string (the path), so
        // check for file URLs before falling through to plain text.
        // Only the path strings are stored — the sandbox must not (and
        // does not) read the file contents of arbitrary user paths.
        if types.contains(.fileURL) || types.contains(.URL) {
            if let urls = pb.readObjects(forClasses: [NSURL.self], options: nil) as? [URL],
               !urls.isEmpty {
                let fileURLs = urls.filter { $0.isFileURL }
                if !fileURLs.isEmpty {
                    let paths = fileURLs.map { $0.path }
                    let summary = paths.count == 1
                        ? (paths.first ?? "")
                        : "\(paths.count) files"
                    return ClipboardItem(
                        type: .files,
                        text: summary,
                        fileURLs: paths,
                        sourceAppBundleID: sourceAppBundleID,
                        sourceAppName: sourceAppName,
                        sourceURL: sourceURL
                    )
                }
            }
        }

        // Images (screenshots, copied pictures).
        if types.contains(.tiff) || types.contains(.png) {
            if let image = NSImage(pasteboard: pb) {
                let name = store.saveImage(image)
                let summary = "Image \(Int(image.size.width)) × \(Int(image.size.height))"
                return ClipboardItem(
                    type: .image,
                    text: summary,
                    imageFileName: name,
                    sourceAppBundleID: sourceAppBundleID,
                    sourceAppName: sourceAppName,
                    sourceURL: sourceURL
                )
            }
        }

        // Rich text: preserve the RTF, keep plain text alongside it.
        if types.contains(.rtf) {
            if let rtf = pb.data(forType: .rtf),
               let text = pb.string(forType: .string), !text.isEmpty {
                return ClipboardItem(
                    type: .richText,
                    text: text,
                    rtfData: rtf,
                    sourceAppBundleID: sourceAppBundleID,
                    sourceAppName: sourceAppName,
                    sourceURL: sourceURL
                )
            }
        }

        // Plain text.
        if let text = pb.string(forType: .string), !text.isEmpty {
            return ClipboardItem(
                type: .text,
                text: text,
                sourceAppBundleID: sourceAppBundleID,
                sourceAppName: sourceAppName,
                sourceURL: sourceURL
            )
        }

        return nil
    }

    /// http(s) URLs already on the pasteboard. File URLs are ignored.
    static func pasteboardHTTPURL(from pb: NSPasteboard) -> String? {
        if let urls = pb.readObjects(forClasses: [NSURL.self], options: nil) as? [URL] {
            if let http = urls.first(where: { $0.scheme?.lowercased() == "http" || $0.scheme?.lowercased() == "https" }) {
                return http.absoluteString
            }
        }
        if let raw = pb.string(forType: .URL),
           let url = URL(string: raw),
           let scheme = url.scheme?.lowercased(),
           scheme == "http" || scheme == "https" {
            return raw
        }
        return nil
    }

    /// Strips known tracker parameters from http(s) URLs in stored text.
    /// If the cleaned text differs and the item was rich text, RTF is dropped
    /// so a later paste uses the cleaned plain URL, not the original rich link.
    private func applyTrackerCleanup(_ item: inout ClipboardItem) {
        guard TrackerURLCleaner.isEnabled else { return }
        guard item.type == .text || item.type == .richText else { return }
        let cleaned = TrackerURLCleaner.clean(item.text)
        guard cleaned != item.text else { return }
        item.text = cleaned
        if item.type == .richText {
            item.rtfData = nil
            item.type = .text
        }
        if TrackerURLCleaner.rewritePasteboard {
            pauseBriefly()
            PasteboardService.shared.writePlainText(cleaned)
        }
    }
}
