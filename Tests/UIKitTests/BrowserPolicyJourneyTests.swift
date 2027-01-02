import Foundation
import FoundationNetworking
import Testing
import UIKitPlatform
@_spi(AndroidKit) @testable import UIKit
@_spi(AndroidKit) @testable import WebKit

private struct StandardDecider: WebPage.NavigationDeciding {}

private final class PageChallengeSender: NSObject, URLAuthenticationChallengeSender, @unchecked Sendable {
    func use(_ credential: URLCredential, for challenge: URLAuthenticationChallenge) { Issue.record("Unexpected credential") }
    func continueWithoutCredential(for challenge: URLAuthenticationChallenge) { Issue.record("Unexpected continuation") }
    func cancel(_ challenge: URLAuthenticationChallenge) { Issue.record("Unexpected cancellation") }
    func performDefaultHandling(for challenge: URLAuthenticationChallenge) { Issue.record("Unexpected direct response") }
    func rejectProtectionSpaceAndContinue(with challenge: URLAuthenticationChallenge) { Issue.record("Unexpected rejection") }
}

extension SharedStateTests {
@MainActor @Suite struct BrowserPolicyJourneyTests {
    @Test func defaultDeciderLeavesChallengesToThePlatform() async {
        let space = URLProtectionSpace(host: "example.org", port: 443, protocol: "https", realm: "Catalog",
                                       authenticationMethod: NSURLAuthenticationMethodHTTPBasic)
        let policy = StandardDecider()
        for attempt in [0, 1] {
            let challenge = URLAuthenticationChallenge(protectionSpace: space, proposedCredential: nil,
                                                       previousFailureCount: attempt, failureResponse: nil, error: nil,
                                                       sender: PageChallengeSender())
            let (disposition, credential) = await policy.decideAuthenticationChallengeDisposition(for: challenge)
            #expect(disposition == .performDefaultHandling && credential == nil)
        }
    }

    @Test func legacyMediaDismissalRequestsBothFullscreenAndPictureInPictureExit() throws {
        let saved = DocumentServicesOverride.webViews
        let views = FakeExtendedWebViews()
        DocumentServicesOverride.webViews = views
        defer { DocumentServicesOverride.webViews = saved }
        let web = WKWebView(frame: UIScreen.main.bounds)
        web.loadHTMLString("<video></video>", baseURL: nil)
        let engine = try #require(views.made.first)
        web.closeAllMediaPresentations()
        let script = try #require(engine.scripts.last)
        #expect(script.contains("exitFullscreen") && script.contains("exitPictureInPicture"))
    }
}
}
