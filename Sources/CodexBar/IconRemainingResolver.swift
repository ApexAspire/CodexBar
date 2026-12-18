import CodexBarCore
import Foundation

enum IconRemainingResolver {
    /// The renderer caches percentages in tenths. This is the smallest robust value that has a distinct cache
    /// key from zero while still rounding to a zero-pixel fill in the 30-pixel meter.
    private static let visibleZeroPercent = 0.1

    /// A binary availability flag is not a measured quota. Leave real windows and amount-only sources alone.
    static func usesNeutralGlyph(provider: UsageProvider, snapshot: UsageSnapshot?) -> Bool {
        let descriptor = ProviderDescriptorRegistry.descriptor(for: provider)
        guard descriptor.metadata.balanceOnly,
              descriptor.presentation.menuCard.movesPrimaryDetailToStatus(snapshot: snapshot),
              let snapshot, let primary = snapshot.primary,
              primary.windowMinutes == nil, primary.resetsAt == nil, primary.quotaLimit == nil,
              primary.usedPercent == 0 || primary.usedPercent == 100,
              snapshot.secondary == nil, snapshot.tertiary == nil,
              snapshot.extraRateWindows?.isEmpty != false else { return false }
        return true
    }

    static func resolvedWindows(
        snapshot: UsageSnapshot,
        style: IconStyle,
        secondaryOverrideWindowID: String? = nil,
        now: Date = Date())
        -> (primary: RateWindow?, secondary: RateWindow?)
    {
        guard let provider = UsageProvider(rawValue: style.rawValue) else {
            return (primary: snapshot.primary, secondary: snapshot.secondary)
        }
        let windows = ProviderDescriptorRegistry.descriptor(for: provider).presentation.iconWindows(
            context: ProviderIconWindowContext(
                snapshot: snapshot,
                secondaryOverrideWindowID: secondaryOverrideWindowID,
                now: now))
        return (primary: windows.primary, secondary: windows.secondary)
    }

    static func resolvedPercents(
        snapshot: UsageSnapshot,
        style: IconStyle,
        showUsed: Bool,
        secondaryOverrideWindowID: String? = nil,
        now: Date = Date())
        -> (primary: Double?, secondary: Double?)
    {
        if let provider = UsageProvider(rawValue: style.rawValue),
           self.usesNeutralGlyph(provider: provider, snapshot: snapshot)
        {
            return (nil, nil)
        }
        let windows = Self.resolvedWindows(
            snapshot: snapshot,
            style: style,
            secondaryOverrideWindowID: secondaryOverrideWindowID,
            now: now)
        var percents = (
            primary: showUsed ? windows.primary?.usedPercent : windows.primary?.remainingPercent,
            secondary: showUsed ? windows.secondary?.usedPercent : windows.secondary?.remainingPercent)
        // Provider style chooses both the usage lanes and provider-specific layout sentinels. This must also
        // apply when the visual rendering style is `.combined`, because the renderer receives provider policy
        // separately from its visual style.
        let presentation = UsageProvider(rawValue: style.rawValue)
            .map { ProviderDescriptorRegistry.descriptor(for: $0).presentation }
        if showUsed,
           presentation?.treatsExhaustedSecondaryIconWindowAsMissing == true,
           let secondary = windows.secondary
        {
            if secondary.remainingPercent <= 0 {
                // Preserve Warp's exhausted/no-bonus layout even though used percent is 100.
                percents.secondary = 0
            } else if percents.secondary == 0 {
                // A zero fill means "lane absent" to IconRenderer; keep an unused bonus lane visible.
                percents.secondary = self.visibleZeroPercent
            }
        }
        return percents
    }

    // MARK: - Fork: labeled stacked text lanes

    /// Lane-aware resolution for surfaces that label the two slots (the stacked "S:"/"W:" text).
    /// Positional `resolvedWindows` would surface a weekly-only Codex payload in the session slot,
    /// so Codex resolves through the consumer projection's semantic lanes instead. Unlabeled icon bars keep
    /// positional fill (deliberate UX call, project-log 2026-07-14).
    static func resolvedStackedWindows(
        snapshot: UsageSnapshot,
        style: IconStyle)
        -> (session: RateWindow?, weekly: RateWindow?)
    {
        // Provider-specific by design: fork stacked text keeps a weekly-only Codex payload off the S: line via its
        // consumer projection.
        if style == .codex {
            let projection = CodexConsumerProjection.make(
                surface: .menuBar,
                context: CodexConsumerProjection.Context(
                    snapshot: snapshot,
                    rawUsageError: nil,
                    liveCredits: nil,
                    rawCreditsError: nil,
                    liveDashboard: nil,
                    rawDashboardError: nil,
                    dashboardAttachmentAuthorized: false,
                    dashboardRequiresLogin: false,
                    now: snapshot.updatedAt))
            return (
                session: projection.rateWindow(for: .session),
                weekly: projection.rateWindow(for: .weekly))
        }
        // Kimi keeps its dropdown order as primary=weekly and secondary=5-hour rate limit.
        // The stacked status item labels semantic lanes, so map those positions explicitly.
        // Provider-specific by design: fork stacked text maps Kimi and ZAI dropdown lane positions to S:/W: semantics.
        if style == IconStyle(provider: .kimi) {
            return (session: snapshot.secondary, weekly: snapshot.primary)
        }
        // ZAI (upstream 0.87 lane layout): primary = 5-hour coding window, secondary = weekly,
        // MCP monthly lives in extra windows. Resolve semantically so S: is always the 5-hour
        // window and W: the weekly cap, falling back to that lane layout when durations are absent.
        if style == IconStyle(provider: .zai) {
            let semantic = ProviderDescriptorRegistry.descriptor(for: .zai).presentation
                .semanticWindows(snapshot: snapshot)
            return (
                session: semantic.session ?? snapshot.primary,
                weekly: semantic.weekly ?? snapshot.secondary)
        }
        // Fork (2026-07-14 ruling): labeled S:/W: text resolves by semantic lane, not position. Upstream's
        // icon windows promote a lone weekly window into the primary slot (right for an unlabeled bar,
        // wrong under an "S:" label), so prefer semantic lanes and use positions only for lanes the
        // provider does not describe semantically — never repeating the other lane's window.
        let windows = self.resolvedWindows(snapshot: snapshot, style: style)
        let semantic = UsageProvider(rawValue: style.rawValue).map {
            ProviderDescriptorRegistry.descriptor(for: $0).presentation.semanticWindows(snapshot: snapshot)
        }
        let session = semantic?.session
            ?? windows.primary.flatMap { $0 == semantic?.weekly ? nil : $0 }
        let weekly = semantic?.weekly
            ?? windows.secondary.flatMap { $0 == session ? nil : $0 }
        return (session: session, weekly: weekly)
    }

    /// The window whose cap is the weekly quota — what pace projection runs against.
    /// Kimi keeps weekly in primary; Abacus bills monthly credits on primary; upstream-layout
    /// providers (including ZAI since 0.87) keep weekly in secondary.
    static func weeklyPaceWindow(
        provider: UsageProvider,
        snapshot: UsageSnapshot)
        -> RateWindow?
    {
        switch provider {
        // Provider-specific by design: fork pace projection reads the weekly-cap lane these providers keep in primary.
        case .abacus, .kimi:
            snapshot.primary
        default:
            snapshot.secondary
        }
    }
}
