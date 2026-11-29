import AppKit
import Carbon
import Foundation

/// Global hotkey: Shift + Cmd + C summons the Copy Drawer popover.
///
/// Implemented with Carbon RegisterEventHotKey — no external dependencies.
/// The hotkey works even when Copy Drawer is not the active app, because the
/// app is a menu-bar (LSUIElement) app that stays running in the background.
final class HotKeyManager {

    static let shared = HotKeyManager()

    /// What the user pressed. Displayed in Settings.
    static let hotKeyDescription = "Shift + Cmd + C"

    var onHotKeyPressed: (() -> Void)?

    private var hotKeyRef: EventHotKeyRef?
    private var handlerRef: EventHandlerRef?

    private init() {}

    func register() {
        unregister()
        // kEventClassKeyboard = 'keyb', kEventHotKeyPressed = 'hkpr'
        var eventType = EventTypeSpec(eventClass: OSType(0x6B657962), eventKind: OSType(0x686B7072))
        let status = InstallEventHandler(
            GetApplicationEventTarget(),
            hotKeyEventHandler,
            1,
            &eventType,
            nil,
            &handlerRef
        )
        guard status == noErr else {
            NSLog("Copy Drawer: InstallEventHandler failed: \(status)")
            return
        }
        let hotKeyID = EventHotKeyID(signature: OSType(0x43504452), id: 1) // "CPDR"
        let modifiers = UInt32(cmdKey | shiftKey)
        let registerStatus = RegisterEventHotKey(
            UInt32(kVK_ANSI_C),
            modifiers,
            hotKeyID,
            GetApplicationEventTarget(),
            0,
            &hotKeyRef
        )
        if registerStatus != noErr {
            NSLog("Copy Drawer: RegisterEventHotKey failed: \(registerStatus)")
        }
    }

    func unregister() {
        if let ref = hotKeyRef {
            UnregisterEventHotKey(ref)
            hotKeyRef = nil
        }
        if let ref = handlerRef {
            RemoveEventHandler(ref)
            handlerRef = nil
        }
    }

    fileprivate func handleHotKey() {
        onHotKeyPressed?()
    }
}

/// Carbon callback. Must be a plain C-compatible function (no captures),
/// so it forwards to the shared singleton.
func hotKeyEventHandler(
    _ nextHandler: EventHandlerCallRef?,
    _ event: EventRef?,
    _ userData: UnsafeMutableRawPointer?
) -> OSStatus {
    HotKeyManager.shared.handleHotKey()
    return noErr
}
