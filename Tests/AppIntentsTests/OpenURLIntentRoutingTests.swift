import AppIntents
import Foundation
import Testing
@testable import UIKit
import UIKitPlatform

@MainActor private final class IntentDestinationApplication: UIApplication {
    var requests: [URL] = []
    var optionCounts: [Int] = []

    override func open(_ url: URL, options: [UIApplication.OpenExternalURLOptionsKey: Any] = [:],
                       completionHandler completion: (@MainActor @Sendable (Bool) -> Void)? = nil) {
        requests.append(url)
        optionCounts.append(options.count)
        let accepted = url.host == "catalog"
        DispatchQueue.main.async { completion?(accepted) }
    }
}

@Suite struct OpenURLIntentRoutingTests {
    @Test func runningAppReturnsAcceptanceOrRejectionToTheIntent() async throws {
        try await _SharedStateLock.run {
            try await checkRouting()
        }
    }

    @MainActor private func checkRouting() async throws {
        let previous = UIApplication._shared
        let app = IntentDestinationApplication()
        UIApplication._shared = app
        defer { UIApplication._shared = previous }
        let accepted = try #require(URL(string: "library-test://catalog/books?title=Blue%20Book"))
        let rejected = try #require(URL(string: "library-test://unavailable/books"))
        _ = try await OpenURLIntent(accepted).perform()
        await #expect(throws: AppIntentError.Unrecoverable.notAllowed) {
            try await OpenURLIntent(rejected).perform()
        }
        #expect(app.requests == [accepted, rejected])
        #expect(app.optionCounts == [0, 0])
    }
}
