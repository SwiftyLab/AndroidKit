// lint-allow: platform: inserting into a conversation is unavailable on Android; the Linux run keeps the checks.
// Messages on Android: an iMessage app's controller and messages compile and are kept as built, and the
// conversation methods refuse.

import Foundation
@testable import Messages
import Testing
import UIKitPlatform
@testable import UIKit

@MainActor
final class SampleMessagesController: MSMessagesAppViewController {
    var received: [URL] = []

    override func willBecomeActive(with conversation: MSConversation) {
        if let url = conversation.selectedMessage?.url { received.append(url) }
    }

    override func didReceive(_ message: MSMessage, conversation: MSConversation) {
        if let url = message.url { received.append(url) }
    }

    override func didSelect(_ message: MSMessage, conversation: MSConversation) {}

    #if !os(Android)
    func share(_ message: MSMessage, completion: @escaping @Sendable ((any Error)?) -> Void) {
        guard let conversation = activeConversation else {
            completion(NSError(domain: MSMessagesErrorDomain, code: 0))
            return
        }
        conversation.insert(message, completionHandler: completion)
    }
    #endif
}

@Suite @MainActor struct MessagesTests {
    @Test func messagesKeepTheirLayout() {
        let message = MSMessage(session: MSSession())
        message.url = URL(string: "https://example.org/share?id=1")
        let layout = MSMessageTemplateLayout()
        layout.imageTitle = "Title"
        layout.imageSubtitle = "Subtitle"
        layout.caption = "Caption"
        layout.trailingCaption = "$$"
        layout.subcaption = "Tap for details"
        message.layout = MSMessageLiveLayout(alternateLayout: layout)
        #expect((message.layout as? MSMessageLiveLayout)?.alternateLayout.caption == "Caption")
        #expect(message.session != nil)
        #expect(MSMessage().session == nil)
    }

    @Test func controllerHasNoConversation() {
        let controller = SampleMessagesController()
        #expect(controller.activeConversation == nil)
        #expect(controller.presentationStyle == .expanded)
        controller.requestPresentationStyle(.compact)
        #expect(controller.presentationStyle != .transcript)
        let conversation = MSConversation()
        let message = MSMessage()
        message.url = URL(string: "https://example.org/a")
        controller.didReceive(message, conversation: conversation)
        #expect(controller.received.count == 1)
        controller.dismiss()
    }

    #if !os(Android)
    @Test func conversationRefusesToInsert() async {
        let conversation = MSConversation()
        let error: (any Error)? = await withCheckedContinuation { continuation in
            conversation.insert(MSMessage(), completionHandler: { continuation.resume(returning: $0) })
        }
        #expect((error as? NSError)?.code == MSMessageErrorCode.apiUnavailableInPresentationContext.rawValue)
        conversation.sendText("Hi", completionHandler: nil)
    }
    #endif
}

// Stickers: the file checks, the view and the browser over a data source.

/// A 1×1 PNG.
private let pixelPNG = Data(base64Encoded: "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8DwHwAFBQIAX8jx0gAAAABJRU5ErkJggg==")!

private func stickerFile(_ name: String, _ data: Data = pixelPNG) throws -> URL {
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent("MessagesTests-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    let url = directory.appendingPathComponent(name)
    try data.write(to: url)
    return url
}

@MainActor final class StickerSource: NSObject, MSStickerBrowserViewDataSource {
    let stickers: [MSSticker]
    init(_ stickers: [MSSticker]) { self.stickers = stickers }
    func numberOfStickers(in stickerBrowserView: MSStickerBrowserView) -> Int { stickers.count }
    func stickerBrowserView(_ stickerBrowserView: MSStickerBrowserView, stickerAt index: Int) -> MSSticker { stickers[index] }
}

@Suite(.serialized, .sharedState) @MainActor struct StickerTests {
    @Test func stickerFilesAreChecked() throws {
        let url = try stickerFile("dot.png")
        let sticker = try MSSticker(contentsOfFileURL: url, localizedDescription: "A dot")
        #expect(sticker.imageFileURL == url)
        #expect(sticker.localizedDescription == "A dot")

        func code(_ body: () throws -> Void) -> Int? {
            do { try body(); return nil } catch { return (error as NSError).domain == MSStickersErrorDomain ? (error as NSError).code : -99 }
        }
        let missing = url.deletingLastPathComponent().appendingPathComponent("none.png")
        #expect(code { _ = try MSSticker(contentsOfFileURL: missing, localizedDescription: "") } == MSMessageErrorCode.fileNotFound.rawValue)
        let text = try stickerFile("note.txt", Data("hi".utf8))
        #expect(code { _ = try MSSticker(contentsOfFileURL: text, localizedDescription: "") } == MSMessageErrorCode.improperFileType.rawValue)
        let big = try stickerFile("big.png", Data(count: 600 * 1024))
        #expect(code { _ = try MSSticker(contentsOfFileURL: big, localizedDescription: "") } == MSMessageErrorCode.stickerFileImproperFileSize.rawValue)
        let web = URL(string: "https://example.org/a.png")!
        #expect(code { _ = try MSSticker(contentsOfFileURL: web, localizedDescription: "") } == MSMessageErrorCode.improperFileURL.rawValue)
    }

    @Test func stickerViewShowsTheImage() throws {
        let sticker = try MSSticker(contentsOfFileURL: try stickerFile("dot.png"), localizedDescription: "A dot")
        let view = MSStickerView(frame: CGRect(x: 0, y: 0, width: 50, height: 50), sticker: sticker)
        let imageView = try #require(view.subviews.first as? UIImageView)
        // The image is decoded by the platform; one that can't decode PNGs leaves it nil.
        let decodes = Platforms.current?.decodeImage([UInt8](pixelPNG)) != nil
        #expect((imageView.image != nil) == decodes)
        #expect(view.accessibilityLabel == "A dot")
        #expect(view.animationDuration == 0)
        view.startAnimating()
        #expect(!view.isAnimating())
        view.sticker = nil
        #expect(imageView.image == nil)
    }

    @Test func browserLaysOutTheDataSourcesStickers() throws {
        let sticker = try MSSticker(contentsOfFileURL: try stickerFile("dot.png"), localizedDescription: "A dot")
        let source = StickerSource(Array(repeating: sticker, count: 7))
        let browser = MSStickerBrowserView(frame: CGRect(x: 0, y: 0, width: 320, height: 400), stickerSize: .regular)
        browser.dataSource = source
        browser.layoutIfNeeded()
        let views = browser._stickerViews
        #expect(views.count == 7)
        // 320 points hold three 100-point columns: the fourth sticker starts the second row.
        #expect(views[3].frame.minY > views[0].frame.maxY)
        #expect(views[1].frame.minX > views[0].frame.maxX)
        #expect(browser._cellFrames(width: 320, count: 1).first?.width == 320.0 / 3)
        #expect(browser._cellFrames(width: 320, count: 1).first.map { $0.width } != MSStickerBrowserView(frame: .zero, stickerSize: .small)._cellFrames(width: 320, count: 1).first?.width)
        browser.setContentOffset(CGPoint(x: 0, y: 10), animated: false)
        #expect(browser.contentOffset.y == 10)
        #expect(MSStickerBrowserView(frame: .zero).stickerSize == .regular)
    }

    @Test func browserControllerIsItsViewsDataSource() {
        let controller = MSStickerBrowserViewController(stickerSize: .large)
        #expect(controller.stickerBrowserView.stickerSize == .large)
        #expect(controller.stickerBrowserView.dataSource === controller)
        #expect(controller.view === controller.stickerBrowserView)
        #expect(controller.numberOfStickers(in: controller.stickerBrowserView) == 0)
    }

    #if !os(Android)
    @Test func asyncConversationMethodsThrow() async {
        let conversation = MSConversation()
        await #expect(throws: (any Error).self) { try await conversation.insertText("Hi") }
        do {
            try await conversation.send(MSMessage())
            Issue.record("sent")
        } catch {
            #expect((error as NSError).code == MSMessageErrorCode.apiUnavailableInPresentationContext.rawValue)
            #expect((error as NSError).domain == MSMessagesErrorDomain)
        }
    }
    #endif

    @Test func criticalMessagingValues() {
        let messenger = MSCriticalSMSMessenger()
        #expect(messenger !== MSCriticalSMSMessenger())
        #expect(MSRecipient(phoneNumber: "+15550100") == MSRecipient(phoneNumber: "+15550100"))
        #expect(MSCriticalMessage(messageText: "Help").messageText == "Help")
        #expect(MSCriticalMessagingAuthorizationStatus(rawValue: 2) == .approved)
        let error = MSCriticalMessagingError.notAuthorized
        #expect(error.errorCode == 3)
        #expect((error as NSError).domain == MSCriticalMessagingError.errorDomain)
        #expect(error.errorDescription != nil)
    }
}
