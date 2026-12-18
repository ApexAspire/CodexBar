#if os(macOS)
import Foundation
import Security
import Testing
@testable import CodexBarCore

struct ClaudeSecurityCLIPromptPolicyTests {
    @Test(arguments: [
        errSecSuccess,
        errSecItemNotFound,
        errSecInteractionNotAllowed,
        errSecUserCanceled,
        errSecAuthFailed,
        errSecNoAccessForItem,
        errSecParam,
    ], [false, true])
    func `shared data read status mapping preserves prompt cooldown semantics`(status: OSStatus, interactive: Bool) {
        let denied = ClaudeOAuthKeychainAccessGate.DeniedUntilStore()
        let data = Data("synthetic".utf8)
        var returned: Data?
        var failure: Int?
        ClaudeOAuthKeychainAccessGate.withDeniedUntilStoreOverrideForTesting(denied) {
            do {
                returned = try ClaudeOAuthCredentialsStore.claudeKeychainDataResult(
                    status: status, result: data as NSData, allowKeychainPrompt: interactive)
            } catch let ClaudeOAuthCredentialsError.keychainError(code) {
                failure = code
            } catch {
                Issue.record("Unexpected error: \(error)")
            }
        }
        let silentMiss = status == errSecItemNotFound || status == errSecInteractionNotAllowed && !interactive
        #expect(returned == (status == errSecSuccess ? data : nil))
        #expect(failure == (status == errSecSuccess || silentMiss ? nil : Int(status)))
        let shouldDeny = [errSecUserCanceled, errSecAuthFailed, errSecNoAccessForItem].contains(status)
            || status == errSecInteractionNotAllowed && interactive
        #expect((denied.deniedUntil != nil) == shouldDeny)
    }

    @Test(arguments: ClaudeOAuthKeychainPromptMode.allCases, [ProviderInteraction.background, .userInitiated])
    func `security CLI launch is prompt free unless stored policy is never`(
        mode: ClaudeOAuthKeychainPromptMode,
        interaction: ProviderInteraction)
    {
        let reads = LockIsolated(0)
        KeychainAccessGate.withTaskOverrideForTesting(false) {
            ClaudeOAuthDirectKeychainReadConsent.withTaskOverrideForTesting(true) {
                ClaudeOAuthKeychainPromptPreference.withTaskOverrideForTesting(mode) {
                    ClaudeOAuthCredentialsStore.withSecurityCLIReadOverrideForTesting(.dynamic { _ in
                        reads.setValue(reads.value + 1)
                        return nil
                    }) {
                        _ = ClaudeOAuthCredentialsStore.readRawClaudeKeychainPayloadViaSecurityCLIIfEnabled(
                            interaction: interaction,
                            readStrategy: .securityCLIExperimental,
                            environment: [:])
                    }
                }
            }
        }
        // `/usr/bin/security` is on Claude Code's item ACL, so the fork reads in the background too.
        let allowed = mode != .never
        #expect(reads.value == (allowed ? 1 : 0))
    }

    @Test(arguments: ClaudeOAuthKeychainReadStrategy.allCases, [false, true])
    func `auto safe sources still allow the prompt free security CLI repair`(
        strategy: ClaudeOAuthKeychainReadStrategy,
        safeOnly: Bool)
    {
        let allowed = ClaudeUsageFetcher.allowsClaudeKeychainRepairWithoutPrompt(
            safeCredentialSourcesOnly: safeOnly,
            readStrategy: strategy)
        #expect(allowed == (!safeOnly || strategy == .securityCLIExperimental))
    }
}
#endif
