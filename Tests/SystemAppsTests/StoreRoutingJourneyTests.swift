import Foundation
import StoreKit
import Testing
@testable import UIKit
import UIKitPlatform

// Record URL checks and reject them before StoreKit can leave the test application.
private final class StoreRoutingApplication: UIApplication {
    nonisolated let checks = AsyncStream<URL>.makeStream()

    nonisolated override func canOpenURL(_ url: URL) -> Bool {
        checks.continuation.yield(url)
        return false
    }
}

extension StoreKitStoreTests {
    @Suite struct StoreRoutingJourneyTests {
        @available(*, deprecated)
        @Test func failedStoreHandoffsCheckTheCorrectPlayPages() async throws {
            try await _SharedStateLock.run {
                try await checkLinks()
            }
        }

        @MainActor private func checkLinks() async throws {
            let original = UIApplication._shared
            let app = StoreRoutingApplication()
            UIApplication._shared = app
            defer {
                UIApplication._shared = original
                app.checks.continuation.finish()
            }
            var requests = app.checks.stream.makeAsyncIterator()
            let scene = UIWindowScene(session: UISceneSession(), connectionOptions: .init())
            let store = UnavailableStoreProvider()
            await #expect(throws: StoreKitError.self) {
                try await store.showManageSubscriptions(in: scene, subscriptionGroupID: "library")
            }
            let management = try #require(await requests.next())
            #expect(management.host == "play.google.com" && management.path == "/store/account/subscriptions")
            SKPaymentQueue().presentCodeRedemptionSheet()
            let redemption = try #require(await requests.next())
            #expect(redemption.host == "play.google.com" && redemption.path == "/redeem")
        }
    }
}
