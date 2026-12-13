import Foundation
import Testing
@testable import CodexBarCore

/// Fork (2b2122288): ZAI/GLM token cost is scanned from Claude Code transcripts and separated by model id.
/// Regression: the upstream 0.87.0 merge added a Claude/Vertex-only precondition on the transcript cache,
/// which trapped the app at launch when the ZAI cost scan ran.
@Suite(.serialized, CostUsageClaudeCacheFixtures())
struct CostUsageScannerZaiGLMTests {
    @Test
    func `zai scan reads only glm turns from claude transcripts into its own cache`() throws {
        let env = try CostUsageTestEnvironment()
        defer { env.cleanup() }
        let day = try env.makeLocalNoon(year: 2026, month: 7, day: 1)
        let events: [[String: Any]] = [
            self.event(day: day, env: env, id: "glm-1", model: "glm-4.6", input: 11),
            self.event(day: day, env: env, id: "claude-1", model: "claude-sonnet-4-5", input: 1000),
        ]
        _ = try env.writeClaudeProjectFile(relativePath: "project/session.jsonl", contents: env.jsonl(events))

        var options = CostUsageScanner.Options(
            claudeProjectsRoots: [env.claudeProjectsRoot], cacheRoot: env.cacheRoot)
        options.refreshMinIntervalSeconds = 0
        let report = try CostUsageScanner.loadDailyReportCancellable(
            provider: .zai,
            since: day,
            until: day,
            now: day,
            options: options,
            checkCancellation: nil)

        #expect(report.summary?.totalInputTokens == 11)
        let zaiCache = CostUsageClaudeCacheIO.cacheFileURL(provider: .zai, cacheRoot: env.cacheRoot)
        let claudeCache = CostUsageClaudeCacheIO.cacheFileURL(provider: .claude, cacheRoot: env.cacheRoot)
        #expect(zaiCache != claudeCache)
    }

    private func event(
        day: Date,
        env: CostUsageTestEnvironment,
        id: String,
        model: String,
        input: Int) -> [String: Any]
    {
        [
            "type": "assistant", "timestamp": env.isoString(for: day), "requestId": id,
            "message": ["id": id, "model": model, "usage": ["input_tokens": input, "output_tokens": 0]],
        ]
    }
}
