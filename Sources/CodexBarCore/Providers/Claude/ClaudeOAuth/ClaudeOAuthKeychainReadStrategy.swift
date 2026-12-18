import Foundation

public enum ClaudeOAuthKeychainReadStrategy: String, Sendable, Codable, CaseIterable {
    case securityFramework
    case securityCLIExperimental
}

public enum ClaudeOAuthKeychainReadStrategyPreference {
    private static let userDefaultsKey = "claudeOAuthKeychainReadStrategy"

    #if DEBUG
    @TaskLocal private static var taskOverride: ClaudeOAuthKeychainReadStrategy?
    #endif

    public static func current(userDefaults: UserDefaults = .standard) -> ClaudeOAuthKeychainReadStrategy {
        #if DEBUG
        if let taskOverride { return taskOverride }
        #endif
        if let raw = userDefaults.string(forKey: self.userDefaultsKey) {
            return ClaudeOAuthKeychainReadStrategy(rawValue: raw) ?? .securityFramework
        }
        #if DEBUG
        // Unit tests must not spawn `/usr/bin/security` against the developer's login keychain.
        if KeychainTestSafety.shouldIsolateUserStateUnderTests() {
            return .securityFramework
        }
        #endif
        return self.forkDefault
    }

    /// Fork divergence from upstream #1879: Claude Code (re)creates `Claude Code-credentials` with
    /// `/usr/bin/security`, so that tool is the only application on the item's ACL and every token refresh
    /// drops any grant CodexBar was given. Security.framework reads therefore fail silently in the background
    /// (or prompt on every refresh), while `/usr/bin/security` reads stay prompt-free. Reading Claude Code's
    /// item still requires the explicit direct-read consent (#2634).
    public static let forkDefault: ClaudeOAuthKeychainReadStrategy = .securityCLIExperimental

    #if DEBUG
    public static func withTaskOverrideForTesting<T>(
        _ strategy: ClaudeOAuthKeychainReadStrategy?,
        operation: () throws -> T) rethrows -> T
    {
        try self.$taskOverride.withValue(strategy) {
            try operation()
        }
    }

    public static func withTaskOverrideForTesting<T>(
        _ strategy: ClaudeOAuthKeychainReadStrategy?,
        operation: () async throws -> T) async rethrows -> T
    {
        try await self.$taskOverride.withValue(strategy) {
            try await operation()
        }
    }

    public static var currentTaskOverrideForTesting: ClaudeOAuthKeychainReadStrategy? {
        self.taskOverride
    }
    #endif
}
