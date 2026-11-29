import AppKit
import CoreGraphics
import Foundation

/// Reads from / writes to the system pasteboard, and performs auto-paste.
///
/// Auto-paste simulates Cmd+V with a CGEvent. That requires Accessibility
/// permission (System Settings > Privacy & Security > Accessibility).
/// When it is not granted, picking an item still copies it — the user just
/// pastes manually with Cmd+V.
final class PasteboardService {

    static let shared = PasteboardService()

    private init() {}

    // MARK: - Accessibility

    var isAccessibilityGranted: Bool {
        AXIsProcessTrusted()
    }

    /// Shows the system prompt asking for Accessibility, if not yet granted.
    /// Returns true when already granted.
    @discardableResult
    func requestAccessibilityIfNeeded() -> Bool {
        if isAccessibilityGranted { return true }
        let options = ["AXTrustedCheckOptionPrompt": true] as CFDictionary
        return AXIsProcessTrustedWithOptions(options)
    }

    // MARK: - Writing

    /// Writes an item back to the general pasteboard.
    /// - Parameter plainTextOnly: when true, only the plain-text string is
    ///   written (no RTF / formatting).
    func writeToPasteboard(_ item: ClipboardItem, plainTextOnly: Bool = false) {
        let pb = NSPasteboard.general
        pb.clearContents()
        switch item.type {
        case .text:
            pb.setString(item.text, forType: .string)
        case .richText:
            if plainTextOnly {
                pb.setString(item.text, forType: .string)
            } else if let rtf = item.rtfData {
                pb.setData(rtf, forType: .rtf)
                pb.setString(item.text, forType: .string)
            } else {
                pb.setString(item.text, forType: .string)
            }
        case .image:
            if let image = HistoryStore.shared.image(for: item) {
                pb.writeObjects([image])
            }
        case .files:
            // Store only path strings; do not read file contents. Writing the
            // file URLs back onto the pasteboard does not require the sandbox
            // to open those paths. If none can be reconstructed, fall back to
            // the path summary as plain text so a paste still does something.
            let urls = item.fileURLs.map { URL(fileURLWithPath: $0) as NSURL }
            if !urls.isEmpty {
                pb.writeObjects(urls)
            } else if !item.text.isEmpty {
                pb.setString(item.text, forType: .string)
            }
        }
    }

    /// Writes plain text only (used for "Copy only" and for plain paste).
    func writePlainText(_ text: String) {
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString(text, forType: .string)
    }

    // MARK: - Auto-paste (Cmd+V simulation)

    /// Simulates Cmd+V after a short delay, so the popover can hide first.
    /// - Returns: false when Accessibility is not granted (caller should
    ///   show the copy-only notice instead).
    @discardableResult
    func autoPaste(after delay: TimeInterval = 0.15) -> Bool {
        guard isAccessibilityGranted else { return false }
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
            self.sendCommandV()
        }
        return true
    }

    private func sendCommandV() {
        guard let source = CGEventSource(stateID: .hidSystemState) else { return }
        // Virtual key 0x09 is 'V' on a US keyboard layout.
        let keyDown = CGEvent(keyboardEventSource: source, virtualKey: 0x09, keyDown: true)
        let keyUp = CGEvent(keyboardEventSource: source, virtualKey: 0x09, keyDown: false)
        keyDown?.flags = .maskCommand
        keyUp?.flags = .maskCommand
        keyDown?.post(tap: .cghidEventTap)
        keyUp?.post(tap: .cghidEventTap)
    }
}
