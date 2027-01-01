import Foundation
import Testing
import UIKitPlatform
import UserNotifications

/// Remote notifications on Firebase Cloud Messaging.
@Suite struct FirebaseRemotePushTests {
    /// The messages a provider handed to the app, and the registrations it reported.
    final class Received: @unchecked Sendable {
        private let lock = NSLock()
        private var _messages: [RemotePushMessage] = []
        private var _tokens: [Data] = []
        var messages: [RemotePushMessage] { lock.withLock { _messages } }
        var tokens: [Data] { lock.withLock { _tokens } }
        func add(_ message: RemotePushMessage) { lock.withLock { _messages.append(message) } }
        func add(_ result: Result<Data, any Error>) { if case .success(let token) = result { lock.withLock { _tokens.append(token) } } }
    }

    private func fcm(token: String = "fcm-token-1") -> FakePlayLibraries {
        let play = FakePlayLibraries(available: ["Messaging"])
        play.answer("Messaging", "token", with: .succeeded(["token": .string(token)]))
        play.answer("Messaging", "deleteToken", with: .succeeded([:]))
        return play
    }

    @Test func theDeviceTokenIsFCMsRegistrationToken() {
        let play = fcm()
        let received = Received()
        let provider = FirebaseRemotePushProvider(libraries: { play }, deliver: received.add)
        provider.register(completion: received.add)
        #expect(received.tokens == [Data("fcm-token-1".utf8)])
        #expect(play.calls.map(\.operation) == ["token"])
    }

    @Test func messagesReachTheAppWithTheirNotification() {
        let play = fcm()
        let received = Received()
        let provider = FirebaseRemotePushProvider(libraries: { play }, deliver: received.add)
        provider.register(completion: received.add)
        play.send("Messaging", [
            "type": "message", "messageID": "0:1700000000%abc", "data": ["order": "42"],
            "notification": ["title": "Parcel shipped", "body": "Arrives Friday", "tag": "orders"],
        ])
        let message = try? #require(received.messages.first)
        #expect(message?.data == ["order": "42"])
        #expect(message?.messageID == "0:1700000000%abc")
        #expect(message?.notification == .init(title: "Parcel shipped", body: "Arrives Friday", tag: "orders"))
        // A data message has no notification part.
        play.send("Messaging", ["type": "message", "data": ["sync": "1"]])
        #expect(received.messages.count == 2 && received.messages[1].notification == nil)
    }

    @Test func aRotatedTokenIsReportedUntilUnregistering() {
        let play = fcm()
        let received = Received()
        let provider = FirebaseRemotePushProvider(libraries: { play }, deliver: received.add)
        provider.register(completion: received.add)
        play.send("Messaging", ["type": "token", "token": "fcm-token-2"])
        #expect(received.tokens == [Data("fcm-token-1".utf8), Data("fcm-token-2".utf8)])
        provider.unregister()
        play.send("Messaging", ["type": "token", "token": "fcm-token-3"])
        #expect(received.tokens.count == 2)
        #expect(play.calls.map(\.operation) == ["token", "deleteToken"])
    }

    @Test func messagesArriveBeforeRegisteringOnceReceivingStarts() {
        let play = fcm()
        let received = Received()
        let provider = FirebaseRemotePushProvider(libraries: { play }, deliver: received.add)
        provider.startReceiving()
        provider.startReceiving()
        play.send("Messaging", ["type": "message", "data": ["a": "b"]])
        #expect(received.messages.count == 1)
    }

    @Test func withoutFirebaseRegisteringFailsAndSaysWhy() {
        for play in [FakePlayLibraries(available: []), nil] {
            let provider = FirebaseRemotePushProvider(libraries: { play }, deliver: { _ in })
            var failure: (any Error)?
            provider.register { if case .failure(let error) = $0 { failure = error } }
            #expect((failure as NSError?)?.localizedDescription.contains("firebase-messaging") == true)
            #expect(play?.calls.isEmpty ?? true)
        }
    }

    @Test func theDefaultIsFCM() {
        #expect(RemotePush.provider is FirebaseRemotePushProvider)
    }
}
