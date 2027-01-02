import Foundation
import Testing
import UIKitPlatform
@testable import UIKit
@testable import Messages

@Suite(.serialized, .sharedState) @MainActor struct StickerBrowserAvailabilityTests {
    @Test func emptyBrowserKeepsAnInsetViewportWithoutRequestingASticker() throws {
        let controller = MSStickerBrowserViewController(stickerSize: .regular)
        controller.loadViewIfNeeded()
        let browser = controller.stickerBrowserView
        browser.frame = CGRect(x: 0, y: 0, width: 300, height: 180)
        browser.contentInset = UIEdgeInsets(top: 8, left: 12, bottom: 8, right: 18)
        browser.reloadData()
        browser.layoutIfNeeded()
        let viewport = try #require(browser.subviews.compactMap { $0 as? UIScrollView }.first)
        #expect(viewport.contentSize == CGSize(width: 270, height: 0))
        #expect(browser._stickerViews.isEmpty)
        #expect(controller.view === browser)
    }

    @Test func missingConversationMapsToThePublicMessagesErrorCode() {
        let error = MSConversation.unavailableError
        #expect(error.domain == MSMessagesErrorDomain)
        #expect(MSMessageErrorCode(rawValue: error.code) == .apiUnavailableInPresentationContext)
    }
}
