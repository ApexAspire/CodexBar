/// Controls what the menu bar displays when brand icon mode is enabled.
enum MenuBarDisplayMode: String, CaseIterable, Identifiable {
    case percent
    case pace
    case both
    case resetTime
    /// Fork: session and weekly percentages as two stacked, severity-coloured text lines
    /// (e.g. S: 4% / W: 71%). Stored under the same `menuBarDisplayMode` default.
    case stackedText

    var id: String {
        self.rawValue
    }
}
