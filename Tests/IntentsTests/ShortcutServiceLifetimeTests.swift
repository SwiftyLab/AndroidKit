import Foundation
@testable import Intents
import Testing

@Suite struct ShortcutServiceLifetimeTests {
    @MainActor @Test func authorizationDoesNotRetainServicesOrInvalidateLocalShortcuts() async throws {
        let request = INPlayMediaIntent()
        request.suggestedInvocationPhrase = "Play the morning mix"
        let shortcut = try #require(INShortcut(intent: request))
        let voice = INVoiceShortcut(identifier: UUID(), invocationPhrase: "Morning mix", shortcut: shortcut)
        let relevant = INRelevantShortcut(shortcut: shortcut)
        relevant.widgetKind = "morning.mix"

        // These internal initializers create local objects. Siri's shared stores and
        // donation methods are unavailable on Android, even after asking for access.
        let result: (INSiriAuthorizationStatus, Bool) = await withCheckedContinuation { continuation in
            let center = INVoiceShortcutCenter()
            let store = INRelevantShortcutStore()
            let vocabulary = INVocabulary()
            let media = INUpcomingMediaManager()
            INPreferences.requestSiriAuthorization { [weak center, weak store, weak vocabulary, weak media] status in
                let released = center == nil && store == nil && vocabulary == nil && media == nil
                continuation.resume(returning: (status, released))
            }
        }
        #expect(result.0 == .restricted)
        #expect(result.1)
        #expect(INPreferences.siriAuthorizationStatus() == .restricted)
        #expect(voice.shortcut == relevant.shortcut)
        #expect(voice.shortcut.intent === request)
        #expect(relevant.widgetKind == "morning.mix")
        let restored = INShortcut._unconditionallyBridgeFromObjectiveC(relevant.shortcut._bridgeToObjectiveC())
        #expect(restored.intent?.suggestedInvocationPhrase == "Play the morning mix")
    }
}
