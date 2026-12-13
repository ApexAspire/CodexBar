import CodexBarCore
import Foundation

/// Fork: severity of a stacked-text lane; drives the green/yellow/red indicator colouring.
enum UsageSeverity: Equatable {
    case normal
    case warning
    case critical

    init(usedPercent: Double) {
        switch usedPercent {
        case 95...:
            self = .critical
        case 80...:
            self = .warning
        default:
            self = .normal
        }
    }

    static func from(window: RateWindow?, showUsed _: Bool) -> UsageSeverity {
        guard let window else {
            return .normal
        }
        return UsageSeverity(usedPercent: window.usedPercent)
    }

    var debugLabel: String {
        switch self {
        case .normal:
            "ok"
        case .warning:
            "warn"
        case .critical:
            "crit"
        }
    }
}

/// Fork: the two labelled lines shown by the stacked text menu-bar mode.
struct StackedTextLines: Equatable {
    let session: String
    let weekly: String
    let sessionSeverity: UsageSeverity
    let weeklySeverity: UsageSeverity
}

enum MenuBarDisplayText {
    // MARK: - Fork: stacked text lines

    private static func stackedPercentValue(window: RateWindow?, showUsed: Bool) -> Int? {
        guard let window else { return nil }
        let percent = showUsed ? window.usedPercent : window.remainingPercent
        return Int(min(100, max(0, percent)).rounded())
    }

    static func stackedPercentLines(
        sessionWindow: RateWindow?,
        weeklyWindow: RateWindow?,
        showUsed: Bool)
        -> StackedTextLines?
    {
        let session = self.stackedPercentValue(window: sessionWindow, showUsed: showUsed)
        let weekly = self.stackedPercentValue(window: weeklyWindow, showUsed: showUsed)
        guard session != nil || weekly != nil else {
            return nil
        }
        return StackedTextLines(
            session: "S:\(session.map { "\($0)%" } ?? "--")",
            weekly: "W:\(weekly.map { "\($0)%" } ?? "--")",
            sessionSeverity: UsageSeverity.from(window: sessionWindow, showUsed: showUsed),
            weeklySeverity: UsageSeverity.from(window: weeklyWindow, showUsed: showUsed))
    }

    /// DeepSeek-specific stacked display: top line is rolling last-24h spend (from local balance
    /// sampling; falls back to the platform's today bucket until history warms), bottom line is
    /// current balance.
    /// Severity on the balance line drives the dot colour: critical < $1, warning < $5, normal otherwise.
    static func deepSeekStackedLines(snapshot: UsageSnapshot) -> StackedTextLines? {
        guard let usage = snapshot.deepseekBalance else { return nil }
        let symbol = usage.currencySymbol

        let spendText: String = if let spend = usage.last24hCost ?? usage.todayCost {
            "S:\(symbol)\(String(format: "%.2f", max(0, spend)))"
        } else {
            "S:—"
        }

        let balanceText: String = if let totalBalance = usage.totalBalance {
            "B:\(symbol)\(String(format: "%.2f", totalBalance))"
        } else {
            "B:—"
        }

        let balanceSeverity: UsageSeverity = if let balance = usage.totalBalance {
            if balance < 1.0 {
                .critical
            } else if balance < 5.0 {
                .warning
            } else {
                .normal
            }
        } else {
            .normal
        }

        return StackedTextLines(
            session: spendText,
            weekly: balanceText,
            sessionSeverity: .normal,
            weeklySeverity: balanceSeverity)
    }

    static func prefixedValue(
        from text: String?,
        prefix: String,
        removingSuffix suffix: String = "")
        -> String?
    {
        guard let rawValue = text?.trimmingCharacters(in: .whitespacesAndNewlines),
              rawValue.hasPrefix(prefix)
        else {
            return nil
        }
        var value = rawValue.dropFirst(prefix.count).trimmingCharacters(in: .whitespacesAndNewlines)
        if !suffix.isEmpty, value.hasSuffix(suffix) {
            value = String(value.dropLast(suffix.count)).trimmingCharacters(
                in: .whitespacesAndNewlines)
        }
        return value.isEmpty ? nil : value
    }

    static func deepSeekBalanceText(snapshot: UsageSnapshot?) -> String? {
        guard
            let rawValue = snapshot?.primary?.resetDescription?
                .trimmingCharacters(in: .whitespacesAndNewlines),
                !rawValue.isEmpty,
                rawValue.hasPrefix("$") || rawValue.hasPrefix("¥")
        else {
            return nil
        }

        let balance = rawValue.split(separator: " ", maxSplits: 1).first
        return balance.map(String.init)
    }

    static func percentText(window: RateWindow?, showUsed: Bool, estimated: Bool = false) -> String? {
        guard let window else { return nil }
        let percent = showUsed ? window.usedPercent : window.remainingPercent
        return "\(estimated ? "~" : "")\(UsageFormatter.percentString(percent))"
    }

    static func paceText(pace: UsagePace?, reservePositive: Bool = false) -> String? {
        guard let pace else { return nil }
        let deltaValue = Int(abs(pace.deltaPercent).rounded())
        if deltaValue == 0 {
            return "0%"
        }
        let sign = (pace.deltaPercent >= 0) != reservePositive ? "+" : "-"
        return "\(sign)\(deltaValue)%"
    }

    /// Combined "session · weekly" menu-bar text shared by providers that expose both a
    /// session (5h) and weekly (7d) lane, e.g. Codex and Claude.
    static func combinedSessionWeeklyPercentText(
        sessionWindow: RateWindow?,
        weeklyWindow: RateWindow?,
        showUsed: Bool,
        resetTimeDisplayStyle: ResetTimeDisplayStyle = .countdown,
        showsResetTimeWhenExhausted: Bool = false,
        now: Date = .init())
        -> String?
    {
        var parts: [String] = []
        if let sessionWindow,
           let session = self.laneValueText(
               window: sessionWindow,
               showUsed: showUsed,
               resetTimeDisplayStyle: resetTimeDisplayStyle,
               showsResetTimeWhenExhausted: showsResetTimeWhenExhausted,
               now: now)
        {
            parts.append("\(self.sessionWindowLabel(window: sessionWindow)) \(session)")
        }
        if let weeklyWindow,
           let weekly = self.laneValueText(
               window: weeklyWindow,
               showUsed: showUsed,
               resetTimeDisplayStyle: resetTimeDisplayStyle,
               showsResetTimeWhenExhausted: showsResetTimeWhenExhausted,
               now: now)
        {
            parts.append("W \(weekly)")
        }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    private static func laneValueText(
        window: RateWindow,
        showUsed: Bool,
        resetTimeDisplayStyle: ResetTimeDisplayStyle,
        showsResetTimeWhenExhausted: Bool,
        now: Date) -> String?
    {
        if let resetText = self.exhaustedResetText(
            window: window,
            enabled: showsResetTimeWhenExhausted,
            style: resetTimeDisplayStyle,
            now: now)
        {
            return resetText
        }
        return self.percentText(window: window, showUsed: showUsed)
    }

    private static func sessionWindowLabel(window: RateWindow) -> String {
        guard let minutes = window.windowMinutes, minutes > 0 else { return "S" }
        guard minutes.isMultiple(of: 60) else { return "\(minutes)m" }
        return "\(minutes / 60)h"
    }

    static func displayText(
        mode: MenuBarDisplayMode,
        percentWindow: RateWindow?,
        pace: UsagePace? = nil,
        paceReservePositive: Bool = false,
        showUsed: Bool,
        estimated: Bool = false,
        resetTimeDisplayStyle: ResetTimeDisplayStyle = .countdown,
        showsResetTimeWhenExhausted: Bool = false,
        now: Date = .init()) -> String?
    {
        if mode != .resetTime,
           showsResetTimeWhenExhausted,
           let percentWindow,
           percentWindow.remainingPercent <= 0
        {
            if let resetText = self.exhaustedResetText(
                window: percentWindow,
                enabled: true,
                style: resetTimeDisplayStyle,
                now: now)
            {
                return resetText
            }
            // Smart mode cannot replace an exhausted percentage unless the reset is concrete, future,
            // and schedulable. Preserve the quota signal in pace/both modes too; a pace from another
            // combined lane must not hide that this displayed lane is already exhausted.
            return self.percentText(window: percentWindow, showUsed: showUsed, estimated: estimated)
        }
        switch mode {
        case .percent:
            return self.percentText(window: percentWindow, showUsed: showUsed, estimated: estimated)
        case .pace:
            // Pace can be temporarily unavailable near a reset or when a provider omits window metadata.
            // Keep the selected quota visible instead of collapsing the status item to an icon-only state.
            return self.paceText(pace: pace, reservePositive: paceReservePositive)
                ?? self.percentText(window: percentWindow, showUsed: showUsed, estimated: estimated)
        case .both:
            guard let percent = percentText(window: percentWindow, showUsed: showUsed, estimated: estimated)
            else { return nil }
            // Fall back to percent-only when pace is unavailable (e.g. Copilot)
            guard let paceText = Self.paceText(pace: pace, reservePositive: paceReservePositive) else { return percent }
            return "\(percent) · \(paceText)"
        case .resetTime:
            guard let percentWindow else { return nil }
            return self.resetTimeText(window: percentWindow, style: resetTimeDisplayStyle, now: now)
                ?? self.percentText(window: percentWindow, showUsed: showUsed, estimated: estimated)
        case .stackedText:
            // Fork: stacked text renders its own two-line image; no single-line title.
            return nil
        }
    }

    /// "↻ …" reset text for a window, or nil when it carries no usable reset metadata.
    static func resetTimeText(
        window: RateWindow,
        style: ResetTimeDisplayStyle,
        now: Date) -> String?
    {
        if let resetsAt = window.resetsAt {
            let description = switch style {
            case .countdown:
                UsageFormatter.resetCountdownDescription(from: resetsAt, now: now)
            case .absolute:
                UsageFormatter.resetDescription(from: resetsAt, now: now)
            }
            return "↻ \(description)"
        }
        if let resetDescription = self.resetMetadataText(window.resetDescription) {
            return "↻ \(resetDescription)"
        }
        return nil
    }

    /// Smart-mode replacement: when enabled and the quota is exhausted (0% remaining, regardless of
    /// whether the display shows used or remaining), surface the reset time instead of a dead percent.
    ///
    /// Requires a concrete, still-future `resetsAt`. The smart option only replaces the percent when it
    /// has a reset time it can both render as a live countdown/clock AND hand to the refresh scheduler,
    /// so the lane keeps ticking and flips back to the percentage once the reset passes. Windows with
    /// only textual reset metadata (`resetDescription`, no `resetsAt`) or an already-elapsed reset can't
    /// be scheduled, so they keep showing the percent instead of freezing on stale reset text.
    private static func exhaustedResetText(
        window: RateWindow?,
        enabled: Bool,
        style: ResetTimeDisplayStyle,
        now: Date) -> String?
    {
        guard enabled, let window, window.remainingPercent <= 0 else { return nil }
        guard let resetsAt = window.resetsAt, resetsAt > now else { return nil }
        return self.resetTimeText(window: window, style: style, now: now)
    }

    private static func resetMetadataText(_ description: String?) -> String? {
        guard let description else { return nil }
        let trimmed = description.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        // RateWindow.resetDescription predates provider-specific detail fields and is also used for
        // request/token summaries. Only trust phrases that explicitly describe reset timing.
        let normalized = trimmed.lowercased()
        let resetPrefixes = [
            "reset ", "resets ", "in ", "today ", "today,", "tomorrow ", "tomorrow,", "next ",
            "expire ", "expires ", "refill ", "refills ",
        ]
        let exactResetDescriptions = ["today", "tomorrow", "expired", "now", "soon"]
        return exactResetDescriptions.contains(normalized) || resetPrefixes.contains(where: normalized.hasPrefix)
            ? trimmed
            : nil
    }
}
