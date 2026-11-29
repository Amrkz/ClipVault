import Foundation
import ServiceManagement

/// Launch at login, via the modern SMAppService API (macOS 13+).
/// No helper app, no LaunchAgent plist to maintain by hand.
enum LaunchAtLogin {

    static var isEnabled: Bool {
        SMAppService.mainApp.status == .enabled
    }

    static func setEnabled(_ enabled: Bool) {
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
        } catch {
            NSLog("Copy Drawer: launch-at-login failed: \(error)")
        }
    }
}
