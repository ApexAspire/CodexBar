import CodexBarCore
import Foundation

extension UsageMenuCardView.Model {
    static func deepSeekSupplementalMetrics(input: Input) -> [Metric] {
        // Provider-specific by design: only DeepSeek publishes the locally sampled rolling-spend figure.
        guard input.provider == .deepseek, let snapshot = input.snapshot,
              let metric = Self.deepSeekLast24hMetric(snapshot: snapshot)
        else { return [] }
        return [metric]
    }

    /// Fork: rolling last-24h spend computed from locally sampled balance deltas (the platform API only
    /// exposes per-day buckets in its own timezone). Matches the S: figure on the stacked menu bar tile.
    static func deepSeekLast24hMetric(snapshot: UsageSnapshot) -> Metric? {
        guard let usage = snapshot.deepseekBalance, let last24h = usage.last24hCost else { return nil }
        return Metric(
            id: "deepseek-24h-spend",
            title: L("Last 24h"),
            percent: 0,
            percentStyle: .used,
            statusText: String(format: "\(usage.currencySymbol)%.4f", max(0, last24h)),
            resetText: nil,
            detailText: nil,
            detailLeftText: nil,
            detailRightText: nil,
            pacePercent: nil,
            paceOnTop: true)
    }
}
