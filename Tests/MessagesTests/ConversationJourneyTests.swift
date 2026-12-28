import Foundation
import Messages
import Testing
import UIKit
import UIKitPlatform

@Suite(.serialized, .sharedState) @MainActor struct ConversationJourneyTests {
    @Test func callbacksOutsideAnExtensionDoNotInstallAConversation() {
        let controller = MSMessagesAppViewController()
        let conversation = MSConversation()
        let message = MSMessage()
        controller.willBecomeActive(with: conversation)
        controller.didBecomeActive(with: conversation)
        controller.willSelect(message, conversation: conversation)
        controller.didSelect(message, conversation: conversation)
        controller.didReceive(message, conversation: conversation)
        controller.didStartSending(message, conversation: conversation)
        controller.didCancelSending(message, conversation: conversation)
        controller.willTransition(to: .compact)
        controller.didTransition(to: .compact)
        controller.invalidateMessageTintColor()
        #expect(controller.messageTintColor == nil)
        #expect(controller.messageCornerRadius == 0)
        #expect(controller.presentationStyle == .expanded)
        controller.willResignActive(with: conversation)
        controller.didResignActive(with: conversation)
        #expect(controller.activeConversation == nil)
        #expect(conversation.selectedMessage == nil)
    }

    @Test func stickerBrowserPreservesInsetsAndScrollPosition() {
        let frame = CGRect(x: 0, y: 0, width: 320, height: 240)
        let sticker = MSStickerView(frame: frame)
        sticker.startAnimating()
        sticker.stopAnimating()
        #expect(!sticker.isAnimating())
        #expect(sticker.sticker == nil)
        let browser = MSStickerBrowserView(frame: frame)
        browser.contentInset = UIEdgeInsets(top: 20, left: 6, bottom: 2, right: 6)
        browser.contentOffset = CGPoint(x: 0, y: -12)
        #expect(browser.contentOffset.y == -12)
        #expect(browser.contentInset.top == 20)
        #expect(browser.contentInset.right == 6)
    }

    @Test func stickerViewsRequireProgrammaticConstruction() throws {
        let data = try NSKeyedArchiver.archivedData(withRootObject: "sticker", requiringSecureCoding: true)
        let decoder = try NSKeyedUnarchiver(forReadingFrom: data)
        defer { decoder.finishDecoding() }
        #expect(MSStickerBrowserView(coder: decoder) == nil)
        #expect(MSStickerBrowserViewController(coder: decoder) == nil)
        #expect(MSStickerView(coder: decoder) == nil)
    }
}
