import Foundation
import Testing
@testable import CodexBar
@testable import CodexBarCore

/// Regression: the operator's fork config (fork main d3fa4e31a) written by the first 0.87.0 launch.
/// Upgrade must never flip provider enablement or drop ZAI/DeepSeek API-key token accounts.
@Suite(.serialized)
struct ForkConfigUpgradeRegressionTests {
    static let forkConfigJSON = #"""
    {
     "providers": [
      {
       "cookieSource": "off",
       "enabled": true,
       "id": "codex"
      },
      {
       "enabled": false,
       "id": "openai"
      },
      {
       "enabled": false,
       "id": "azureopenai"
      },
      {
       "enabled": true,
       "id": "claude"
      },
      {
       "enabled": false,
       "id": "cursor"
      },
      {
       "enabled": false,
       "id": "opencode"
      },
      {
       "enabled": false,
       "id": "opencodego"
      },
      {
       "enabled": false,
       "id": "alibaba"
      },
      {
       "enabled": false,
       "id": "alibabatokenplan"
      },
      {
       "enabled": false,
       "id": "factory"
      },
      {
       "enabled": false,
       "id": "gemini"
      },
      {
       "enabled": true,
       "id": "antigravity",
       "source": "auto"
      },
      {
       "enabled": false,
       "id": "copilot"
      },
      {
       "enabled": false,
       "id": "devin"
      },
      {
       "enabled": true,
       "id": "zai",
       "tokenAccounts": {
        "accounts": [
         {
          "addedAt": 1794265510.031549,
          "id": "166711B2-4739-4D9D-98D0-5CE14D897679",
          "label": "codexbar-studio",
          "token": "fixture-zai-api-key"
         }
        ],
        "activeIndex": 0,
        "version": 1
       }
      },
      {
       "enabled": false,
       "id": "minimax"
      },
      {
       "enabled": false,
       "id": "manus"
      },
      {
       "enabled": false,
       "id": "kimi"
      },
      {
       "enabled": false,
       "id": "kilo"
      },
      {
       "enabled": false,
       "id": "kiro"
      },
      {
       "enabled": false,
       "id": "vertexai"
      },
      {
       "enabled": false,
       "id": "augment"
      },
      {
       "enabled": false,
       "id": "jetbrains"
      },
      {
       "enabled": false,
       "id": "kimik2"
      },
      {
       "enabled": false,
       "id": "moonshot"
      },
      {
       "enabled": false,
       "id": "amp"
      },
      {
       "enabled": false,
       "id": "t3chat"
      },
      {
       "enabled": false,
       "id": "ollama"
      },
      {
       "enabled": false,
       "id": "synthetic"
      },
      {
       "enabled": false,
       "id": "warp"
      },
      {
       "enabled": false,
       "id": "openrouter"
      },
      {
       "enabled": false,
       "id": "elevenlabs"
      },
      {
       "enabled": false,
       "id": "windsurf"
      },
      {
       "enabled": false,
       "id": "perplexity"
      },
      {
       "enabled": false,
       "id": "mimo"
      },
      {
       "enabled": false,
       "id": "doubao"
      },
      {
       "enabled": false,
       "id": "abacus"
      },
      {
       "enabled": false,
       "id": "mistral"
      },
      {
       "enabled": true,
       "id": "deepseek",
       "tokenAccounts": {
        "accounts": [
         {
          "addedAt": 1794265242.731514,
          "id": "53BC656A-4EF5-4311-9AB2-C77094DB58BA",
          "label": "codexbar",
          "token": "fixture-deepseek-api-key"
         }
        ],
        "activeIndex": 0,
        "version": 1
       }
      },
      {
       "enabled": false,
       "id": "codebuff"
      },
      {
       "enabled": false,
       "id": "crof"
      },
      {
       "enabled": false,
       "id": "venice"
      },
      {
       "enabled": false,
       "id": "commandcode"
      },
      {
       "enabled": false,
       "id": "stepfun"
      },
      {
       "enabled": false,
       "id": "bedrock"
      },
      {
       "enabled": false,
       "id": "grok"
      },
      {
       "enabled": false,
       "id": "groq"
      },
      {
       "enabled": false,
       "id": "llmproxy"
      },
      {
       "enabled": false,
       "id": "deepgram"
      }
     ],
     "version": 1
    }
    """#

    static let enabledBefore: Set<UsageProvider> = [.codex, .claude, .antigravity, .zai, .deepseek]

    @Test
    func `migrator preserves enabled flags and zai deepseek token accounts`() throws {
        let store = Self.writeFixture(suite: "fork-upgrade-migrator")
        defer { try? FileManager.default.removeItem(at: store.fileURL.deletingLastPathComponent()) }
        let defaults = InMemoryUserDefaults()
        let secrets = ForkUpgradeEmptySecretStore()
        let migrated = try CodexBarConfigMigrator.loadOrMigrate(
            configStore: store,
            userDefaults: defaults,
            keychainAccessDisabled: false,
            stores: Self.legacyStores(secrets: secrets))
        let saved = try #require(try store.load())
        for config in [migrated, saved] {
            Self.expectUpgradePreserved(config)
        }
        // The upgrade rewrite keeps the pre-upgrade bytes for downgrade recovery, owner-only, exactly once.
        let backup = try Data(contentsOf: store.preUpgradeBackupURL)
        #expect(backup == Data(Self.forkConfigJSON.utf8))
        let attributes = try FileManager.default.attributesOfItem(atPath: store.preUpgradeBackupURL.path)
        #expect((attributes[.posixPermissions] as? NSNumber)?.intValue == 0o600)
        try Data("{}".utf8).write(to: store.preUpgradeBackupURL)
        _ = try CodexBarConfigMigrator.loadOrMigrate(
            configStore: store,
            userDefaults: defaults,
            keychainAccessDisabled: false,
            stores: Self.legacyStores(secrets: secrets))
        #expect(try Data(contentsOf: store.preUpgradeBackupURL) == Data("{}".utf8))
    }

    /// The operator's after-state could not have come from this build: every write here appends the providers this
    /// version added, while the damaged file listed only fork-main providers. Fork main (d3fa4e31a) decodes `id` as a
    /// closed enum, so it threw on those additions, fell back to `makeDefault()` and saved over the file.
    @Test
    func `upgrade rewrite lists providers that fork main cannot decode`() throws {
        let store = Self.writeFixture(suite: "fork-upgrade-downgrade-hazard")
        defer { try? FileManager.default.removeItem(at: store.fileURL.deletingLastPathComponent()) }
        _ = try CodexBarConfigMigrator.loadOrMigrate(
            configStore: store,
            userDefaults: InMemoryUserDefaults(),
            keychainAccessDisabled: false,
            stores: Self.legacyStores(secrets: ForkUpgradeEmptySecretStore()))
        let fixtureIDs = try Self.providerIDs(in: Data(Self.forkConfigJSON.utf8))
        let writtenIDs = try Self.providerIDs(in: Data(contentsOf: store.fileURL))
        #expect(writtenIDs.isSuperset(of: fixtureIDs))
        #expect(!writtenIDs.subtracting(fixtureIDs).isEmpty)
    }

    @Test
    @MainActor
    func `provider detection never rewrites enablement in an existing config`() async throws {
        let store = Self.writeFixture(suite: "fork-upgrade-detection")
        defer { try? FileManager.default.removeItem(at: store.fileURL.deletingLastPathComponent()) }
        // Fresh defaults model a reset or relocated defaults domain: detection has never recorded completion.
        let settings = Self.makeSettings(store: store, defaults: InMemoryUserDefaults())
        #expect(settings.providerDetectionCompleted)
        await settings.applyProviderDetection()
        await settings.configPersistTask?.value
        await settings.configPersistWriteTask?.value
        Self.expectUpgradePreserved(settings.config)
        try Self.expectUpgradePreserved(#require(try store.load()))
    }

    @Test
    @MainActor
    func `fresh install still runs provider detection`() {
        let store = testConfigStore(suiteName: "fork-upgrade-fresh-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: store.fileURL.deletingLastPathComponent()) }
        let settings = Self.makeSettings(store: store, defaults: InMemoryUserDefaults())
        #expect(!settings.providerDetectionCompleted)
    }

    @Test
    @MainActor
    func `zai and deepseek fetch environments read the preserved token accounts`() {
        let store = Self.writeFixture(suite: "fork-upgrade-env")
        defer { try? FileManager.default.removeItem(at: store.fileURL.deletingLastPathComponent()) }
        let settings = Self.makeSettings(store: store, defaults: InMemoryUserDefaults())
        let zai = ProviderRegistry.makeEnvironment(base: [:], provider: .zai, settings: settings, tokenOverride: nil)
        #expect(zai[ZaiSettingsReader.apiTokenKey] == "fixture-zai-api-key")
        #expect(ZaiSettingsReader.apiToken(environment: zai) == "fixture-zai-api-key")
        let deepseek = ProviderRegistry.makeEnvironment(
            base: [:], provider: .deepseek, settings: settings, tokenOverride: nil)
        #expect(deepseek[DeepSeekSettingsReader.apiKeyEnvironmentKey] == "fixture-deepseek-api-key")
        #expect(DeepSeekSettingsReader.apiKey(environment: deepseek) == "fixture-deepseek-api-key")
    }

    @Test
    @MainActor
    func `entries from a newer build survive this build untouched`() async throws {
        var object = try #require(
            try JSONSerialization.jsonObject(with: Data(Self.forkConfigJSON.utf8)) as? [String: Any])
        var providers = try #require(object["providers"] as? [[String: Any]])
        providers.insert(["id": "futureprovider", "enabled": true, "apiKey": "fixture-future-key"], at: 2)
        object["providers"] = providers
        let store = testConfigStore(suiteName: "fork-upgrade-future-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: store.fileURL.deletingLastPathComponent()) }
        try FileManager.default.createDirectory(
            at: store.fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try JSONSerialization.data(withJSONObject: object).write(to: store.fileURL)
        let settings = Self.makeSettings(store: store, defaults: InMemoryUserDefaults())
        settings.updateProviderConfig(provider: .codex) { $0.extrasEnabled = true }
        await settings.configPersistTask?.value
        await settings.configPersistWriteTask?.value
        try Self.expectUpgradePreserved(#require(try store.load()))
        let written = try #require(
            try JSONSerialization.jsonObject(with: Data(contentsOf: store.fileURL)) as? [String: Any])
        let future = (written["providers"] as? [[String: Any]])?.first { $0["id"] as? String == "futureprovider" }
        #expect(future?["enabled"] as? Bool == true)
        #expect(future?["apiKey"] as? String == "fixture-future-key")
    }

    @Test
    @MainActor
    func `settings store bootstrap preserves enabled flags and zai deepseek token accounts`() async throws {
        let store = Self.writeFixture(suite: "fork-upgrade-settings")
        defer { try? FileManager.default.removeItem(at: store.fileURL.deletingLastPathComponent()) }
        let settings = Self.makeSettings(store: store, defaults: InMemoryUserDefaults())
        await settings.configPersistTask?.value
        await settings.configPersistWriteTask?.value
        #expect(!settings.configNeedsReload)
        Self.expectUpgradePreserved(settings.config)
        try Self.expectUpgradePreserved(#require(try store.load()))
    }

    @MainActor
    static func makeSettings(store: CodexBarConfigStore, defaults: UserDefaults) -> SettingsStore {
        let secrets = ForkUpgradeEmptySecretStore()
        return SettingsStore(
            userDefaults: defaults,
            configStore: store,
            zaiTokenStore: secrets,
            syntheticTokenStore: secrets,
            codexCookieStore: secrets,
            claudeCookieStore: secrets,
            cursorCookieStore: secrets,
            opencodeCookieStore: secrets,
            factoryCookieStore: secrets,
            minimaxCookieStore: secrets,
            minimaxAPITokenStore: secrets,
            kimiTokenStore: secrets,
            augmentCookieStore: secrets,
            ampCookieStore: secrets,
            copilotTokenStore: secrets,
            tokenAccountStore: ForkUpgradeEmptyAccountStore(),
            performInitialProviderDetection: false)
    }

    static func providerIDs(in data: Data) throws -> Set<String> {
        let object = try JSONSerialization.jsonObject(with: data) as? [String: Any]
        let providers = object?["providers"] as? [[String: Any]] ?? []
        return Set(providers.compactMap { $0["id"] as? String })
    }

    static func expectUpgradePreserved(
        _ config: CodexBarConfig,
        sourceLocation: SourceLocation = #_sourceLocation)
    {
        for provider in UsageProvider.allCases {
            guard let entry = config.providerConfig(for: provider.instanceID) else { continue }
            let expected = Self.enabledBefore.contains(provider)
            #expect(
                entry.enabled == expected,
                "\(provider.rawValue) enabled changed to \(String(describing: entry.enabled))",
                sourceLocation: sourceLocation)
        }
        for provider in [UsageProvider.zai, .deepseek] {
            let accounts = config.providerConfig(for: provider.instanceID)?.tokenAccounts?.accounts ?? []
            #expect(accounts.count == 1, "\(provider.rawValue) lost tokenAccounts", sourceLocation: sourceLocation)
            #expect(
                accounts.first?.token == "fixture-\(provider.rawValue)-api-key",
                sourceLocation: sourceLocation)
        }
        #expect(config.providerConfig(for: .antigravity)?.tokenAccounts == nil, sourceLocation: sourceLocation)
        #expect(config.providerConfig(for: .codex)?.cookieSource == .off, sourceLocation: sourceLocation)
    }

    static func writeFixture(suite: String) -> CodexBarConfigStore {
        let store = testConfigStore(suiteName: "\(suite)-\(UUID().uuidString)")
        try? FileManager.default.createDirectory(
            at: store.fileURL.deletingLastPathComponent(),
            withIntermediateDirectories: true)
        try? Data(Self.forkConfigJSON.utf8).write(to: store.fileURL)
        return store
    }

    fileprivate static func legacyStores(secrets: ForkUpgradeEmptySecretStore) -> CodexBarConfigMigrator.LegacyStores {
        CodexBarConfigMigrator.LegacyStores(
            zaiTokenStore: secrets,
            syntheticTokenStore: secrets,
            codexCookieStore: secrets,
            claudeCookieStore: secrets,
            cursorCookieStore: secrets,
            opencodeCookieStore: secrets,
            factoryCookieStore: secrets,
            minimaxCookieStore: secrets,
            minimaxAPITokenStore: secrets,
            kimiTokenStore: secrets,
            augmentCookieStore: secrets,
            ampCookieStore: secrets,
            copilotTokenStore: secrets,
            tokenAccountStore: ForkUpgradeEmptyAccountStore())
    }
}

private final class ForkUpgradeEmptySecretStore: ZaiTokenStoring, SyntheticTokenStoring, CookieHeaderStoring,
    MiniMaxCookieStoring, MiniMaxAPITokenStoring, KimiTokenStoring,
    CopilotTokenStoring,
    @unchecked Sendable
{
    func loadToken() throws -> String? { nil }
    func storeToken(_: String?) throws {}
    func loadCookieHeader() throws -> String? { nil }
    func storeCookieHeader(_: String?) throws {}
}

private final class ForkUpgradeEmptyAccountStore: ProviderTokenAccountStoring, @unchecked Sendable {
    func loadAccounts() throws -> [UsageProvider: ProviderTokenAccountData] { [:] }
    func storeAccounts(_: [UsageProvider: ProviderTokenAccountData]) throws {}
    func ensureFileExists() throws -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("codexbar-fork-upgrade-empty-accounts.json")
    }
}
