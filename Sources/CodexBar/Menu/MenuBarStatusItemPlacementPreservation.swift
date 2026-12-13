import Foundation

/// Keeps `NSStatusItem Preferred Position <autosaveName>` across status-item mutations.
///
/// macOS 26 clears that default when a status item is removed or hidden while the app keeps running,
/// and a later item with the same autosave name then lands at the far left of the menu bar. CodexBar
/// removes and hides items for cleanup and recovery, not to forget where the user placed them, so the
/// saved valid position is written back when AppKit clears or corrupts it. Validation uses the same
/// display bounds as creation; unchanged valid positions are left alone, including during termination.
@MainActor
enum MenuBarStatusItemPlacementPreservation {
    @discardableResult
    static func preservingPreferredPosition<T>(
        autosaveName: String,
        defaults: UserDefaults,
        maximumPreferredPosition: Double? = MenuBarStatusItemPlacementPreflight.currentMaximumPreferredPosition(),
        _ body: () -> T) -> T
    {
        guard !autosaveName.isEmpty else { return body() }
        // Fork — Tahoe recovery regression: never delete a saved "Preferred Position" (the preflight
        // `prepare` repair is disabled at creation too). Only write back a position AppKit cleared.
        // A valid saved position is written back if AppKit clears it or replaces it with an invalid one.
        let key = MenuBarStatusItemPlacementPreflight.preferredPositionKey(autosaveName: autosaveName)
        let savedPosition = defaults.object(forKey: key).flatMap { value in
            MenuBarStatusItemPlacementPreflight.shouldClearPreferredPosition(
                value, maximumPreferredPosition: maximumPreferredPosition) ? nil : value
        }
        let result = body()
        if let savedPosition {
            let current = defaults.object(forKey: key)
            if current.map({ MenuBarStatusItemPlacementPreflight.shouldClearPreferredPosition(
                $0, maximumPreferredPosition: maximumPreferredPosition) }) ?? true
            {
                defaults.set(savedPosition, forKey: key)
            }
        }
        return result
    }
}
