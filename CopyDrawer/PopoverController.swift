import AppKit
import SwiftUI

/// Owns the menu-bar item, the popover, and the right-click menu.
final class PopoverController: NSObject {

    private var statusItem: NSStatusItem?
    private var popover: NSPopover?
    private let store: HistoryStore
    private let monitor: ClipboardMonitor
    private var settingsWindowController: NSWindowController?

    init(store: HistoryStore, monitor: ClipboardMonitor) {
        self.store = store
        self.monitor = monitor
        super.init()
        setupStatusItem()
        setupPopover()
        NotificationCenter.default.addObserver(
            forName: .copyDrawerSummon,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.showPopover()
        }
    }

    @objc private func showPopover() {
        if isPopoverShown { return }
        togglePopover()
    }

    // MARK: - Status item

    private func setupStatusItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        item.button?.image = NSImage(systemSymbolName: "doc.on.clipboard", accessibilityDescription: "Copy Drawer")
        item.button?.image?.isTemplate = true
        item.button?.target = self
        item.button?.action = #selector(statusItemClicked(_:))
        item.button?.sendAction(on: [.leftMouseUp, .rightMouseUp])
        statusItem = item
    }

    @objc private func statusItemClicked(_ sender: NSStatusBarButton) {
        guard let event = NSApp.currentEvent else { togglePopover(); return }
        if event.type == .rightMouseUp {
            showContextMenu()
        } else {
            togglePopover()
        }
    }

    private func showContextMenu() {
        let menu = NSMenu()
        let settingsItem = NSMenuItem(title: "Settings…", action: #selector(openSettings), keyEquivalent: ",")
        settingsItem.target = self
        menu.addItem(settingsItem)
        let clearItem = NSMenuItem(title: "Clear History", action: #selector(clearHistory), keyEquivalent: "")
        clearItem.target = self
        menu.addItem(clearItem)
        menu.addItem(.separator())
        let quitItem = NSMenuItem(title: "Quit Copy Drawer", action: #selector(quitApp), keyEquivalent: "q")
        quitItem.target = self
        menu.addItem(quitItem)
        statusItem?.menu = menu
        statusItem?.button?.performClick(nil)
        statusItem?.menu = nil
    }

    @objc private func openSettings() {
        showSettings()
    }

    @objc private func clearHistory() {
        store.clearUnpinned()
    }

    @objc private func quitApp() {
        NSApp.terminate(nil)
    }

    // MARK: - Popover

    private func setupPopover() {
        let popover = NSPopover()
        popover.behavior = .transient
        popover.animates = true
        popover.contentSize = NSSize(width: 420, height: 480)
        let rootView = HistoryListView(
            store: store,
            onPick: { [weak self] item, plainTextOnly in self?.pick(item, plainTextOnly: plainTextOnly) },
            onClose: { [weak self] in self?.hidePopover() }
        )
        popover.contentViewController = NSHostingController(rootView: rootView)
        self.popover = popover
    }

    func togglePopover() {
        guard let popover = popover, let button = statusItem?.button else { return }
        if popover.isShown {
            hidePopover()
        } else {
            PasteRules.rememberDestination()
            popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
            NSApp.activate(ignoringOtherApps: true)
        }
    }

    func hidePopover() {
        popover?.performClose(nil)
    }

    var isPopoverShown: Bool { popover?.isShown ?? false }

    // MARK: - Pick / paste

    private func pick(_ item: ClipboardItem, plainTextOnly: Bool) {
        let rule = PasteRules.actionForRememberedDestination()
        let asPlain = plainTextOnly || rule == .plainText
        // Pause the monitor so our own pasteboard write is not re-recorded.
        monitor.pauseBriefly()
        PasteboardService.shared.writeToPasteboard(item, plainTextOnly: asPlain)
        hidePopover()
        if rule == .copyOnly {
            NotificationCenter.default.post(name: .copyDrawerCopyOnly, object: item)
            return
        }
        let pasted = PasteboardService.shared.autoPaste()
        if !pasted {
            // Accessibility not granted: the item is on the clipboard, and
            // the list view shows a "Copied — press Cmd+V" notice instead.
            NotificationCenter.default.post(name: .copyDrawerCopyOnly, object: item)
        }
    }

    // MARK: - Settings window

    func showSettings() {
        if let controller = settingsWindowController {
            controller.showWindow(nil)
            NSApp.activate(ignoringOtherApps: true)
            return
        }
        let view = SettingsView(store: store) { [weak self] in
            self?.monitor.restart()
        }
        let hosting = NSHostingController(rootView: view)
        let window = NSWindow(contentViewController: hosting)
        window.title = "Copy Drawer Settings"
        window.styleMask = [.titled, .closable]
        window.setContentSize(NSSize(width: 520, height: 640))
        window.center()
        let controller = NSWindowController(window: window)
        settingsWindowController = controller
        controller.showWindow(nil)
        NSApp.activate(ignoringOtherApps: true)
    }
}

extension Notification.Name {
    /// Posted when an item was copied but auto-paste could not run because
    /// Accessibility is not granted. The list view shows the notice.
    static let copyDrawerCopyOnly = Notification.Name("copyDrawerCopyOnly")
}
