import AppIntents
import Foundation

/// State written by the system when a Focus that includes this filter is on.
enum FocusFilterState {
    static let pauseCaptureKey = "focusFilterPauseCapture"

    static var pauseCapture: Bool {
        get { UserDefaults.standard.bool(forKey: pauseCaptureKey) }
        set { UserDefaults.standard.set(newValue, forKey: pauseCaptureKey) }
    }
}

/// Appears under System Settings > Focus > [a Focus] > Filters.
/// When that Focus turns off, the system calls `perform()` again with defaults.
struct CopyDrawerFocusFilter: SetFocusFilterIntent {
    static var title: LocalizedStringResource = "Filter Copy Drawer"
    static var description: IntentDescription? = IntentDescription(
        "Choose how Copy Drawer behaves while this Focus is on."
    )

    @Parameter(title: "Pause clipboard capture", default: false)
    var pauseCapture: Bool

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(
            title: pauseCapture
                ? "Pause clipboard capture"
                : "Keep capturing"
        )
    }

    var appContext: FocusFilterAppContext {
        FocusFilterAppContext()
    }

    static func suggestedFocusFilters(
        for context: FocusFilterSuggestionContext
    ) async -> [CopyDrawerFocusFilter] {
        var paused = CopyDrawerFocusFilter()
        paused.pauseCapture = true
        return [paused]
    }

    func perform() async throws -> some IntentResult {
        FocusFilterState.pauseCapture = pauseCapture
        return .result()
    }
}
