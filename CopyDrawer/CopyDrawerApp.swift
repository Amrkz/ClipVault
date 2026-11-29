import SwiftUI

/// Entry point. The real work lives in AppDelegate (menu bar, monitor,
/// hotkey); there is no main window — Copy Drawer is a menu-bar app.
@main
struct CopyDrawerApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        // An empty Settings scene keeps the app alive in SwiftUI's model
        // without showing a window. Settings are opened from the menu-bar
        // right-click menu via PopoverController.showSettings().
        Settings {
            EmptyView()
        }
    }
}
