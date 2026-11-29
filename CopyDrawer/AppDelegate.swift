import AppKit
import Foundation

/// App delegate: wires the store, the clipboard monitor, the hotkey and
/// the menu-bar popover together. The app has no main window and no Dock
/// icon (LSUIElement = true in Info.plist) — it lives in the menu bar.
final class AppDelegate: NSObject, NSApplicationDelegate {

    private let store = HistoryStore.shared
    private var monitor: ClipboardMonitor!
    private var popoverController: PopoverController!

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Sensible defaults on first launch (only when never set before).
        let defaults = UserDefaults.standard
        if defaults.object(forKey: HistoryStore.historyLimitKey) == nil {
            defaults.set(200, forKey: HistoryStore.historyLimitKey)
        }
        if defaults.object(forKey: HistoryStore.checkIntervalKey) == nil {
            defaults.set(0.5, forKey: HistoryStore.checkIntervalKey)
        }
        if defaults.object(forKey: HistoryStore.ignoredAppsKey) == nil {
            defaults.set([], forKey: HistoryStore.ignoredAppsKey)
        }

        monitor = ClipboardMonitor(store: store)
        popoverController = PopoverController(store: store, monitor: monitor)
        monitor.start()

        HotKeyManager.shared.onHotKeyPressed = { [weak self] in
            DispatchQueue.main.async {
                self?.popoverController.togglePopover()
            }
        }
        HotKeyManager.shared.register()
        if store.isEncrypted {
            Task { await store.unlock() }
        }
        Task { await SpotlightIndex.sync() }

        // If Accessibility was never granted, ask once — auto-paste needs it.
        // The prompt is only shown on first launch; afterwards the user can
        // grant it from Settings > Privacy & Security > Accessibility.
        let promptedKey = "accessibilityPrompted"
        if !PasteboardService.shared.isAccessibilityGranted,
           !defaults.bool(forKey: promptedKey) {
            defaults.set(true, forKey: promptedKey)
            _ = PasteboardService.shared.requestAccessibilityIfNeeded()
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        monitor?.stop()
        HotKeyManager.shared.unregister()
        store.save()
    }
}
