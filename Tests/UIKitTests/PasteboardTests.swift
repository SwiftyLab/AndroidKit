import Foundation
import Testing
@testable import UIKit
import UIKitPlatform

/// A clipboard like Android's: items, and a version that changes with every copy.
private final class FakeClipboard: PasteboardService {
    var stored: [PasteboardItem] = []
    var version: Int64? = 100
    /// How often the items were read (on Android, a read of another app's copy shows a toast).
    var reads = 0
    func items() -> [PasteboardItem] { reads += 1; return stored }
    func setItems(_ items: [PasteboardItem]) {
        stored = items
        version = (version ?? 0) + 1
    }
    var hasText: Bool { !stored.isEmpty }
    var contentsVersion: Int64? { version }
    /// Another app copies something.
    func externalCopy(_ items: [PasteboardItem]) {
        stored = items
        version = (version ?? 0) + 10
    }
}

extension SharedStateTests {
@MainActor @Suite(.serialized) struct PasteboardTests {
    @Test func generalPasteboardUsesTheClipboardService() {
        let platform = HeadlessPlatform(), clipboard = FakeClipboard()
        platform.pasteboard = clipboard
        Platforms.current = platform
        let board = UIPasteboard.general
        let start = board.changeCount

        board.string = "hello"
        #expect(clipboard.stored == [.text("hello")])
        #expect(board.string == "hello")
        #expect(board.hasStrings)
        #expect(board.changeCount == start + 1)

        board.strings = ["a", "b"]
        #expect(clipboard.stored == [.text("a"), .text("b")])
        #expect(board.strings == ["a", "b"])
        #expect(board.numberOfItems == 2)

        board.url = URL(string: "https://example.com/x")
        #expect(clipboard.stored == [.url("https://example.com/x")])
        #expect(board.url?.absoluteString == "https://example.com/x")
        #expect(board.string == "https://example.com/x")
        #expect(board.types == [UIPasteboard._urlType])

        board.strings = nil
        #expect(clipboard.stored.isEmpty)
        #expect(!board.hasStrings)
        #expect(board.string == nil)
        #expect(board.changeCount == start + 4)
    }

    @Test func anotherAppsCopyCountsAsAChange() {
        let platform = HeadlessPlatform(), clipboard = FakeClipboard()
        platform.pasteboard = clipboard
        Platforms.current = platform
        let board = UIPasteboard.general
        let start = board.changeCount
        var notified = 0
        let observer = NotificationCenter.default.addObserver(forName: UIPasteboard.changedNotification, object: nil, queue: nil) { _ in
            notified += 1
        }
        defer { NotificationCenter.default.removeObserver(observer) }

        clipboard.externalCopy([.text("from elsewhere")])
        #expect(board.changeCount == start + 1)
        #expect(notified == 1)
        #expect(board.string == "from elsewhere")
        #expect(board.changeCount == start + 1)
    }

    @Test func anObserverThatReadsTheChangeCountIsNotifiedOnce() {
        let platform = HeadlessPlatform(), clipboard = FakeClipboard()
        platform.pasteboard = clipboard
        Platforms.current = platform
        let board = UIPasteboard.general
        let start = board.changeCount
        var notified = 0, seen = 0
        // Like a screen that shows the count whenever the pasteboard changes.
        let observer = NotificationCenter.default.addObserver(forName: UIPasteboard.changedNotification, object: nil, queue: nil) { _ in
            notified += 1
            MainActor.assumeIsolated { seen = UIPasteboard.general.changeCount }
        }
        defer { NotificationCenter.default.removeObserver(observer) }

        clipboard.externalCopy([.text("from elsewhere")])
        #expect(board.changeCount == start + 1)
        #expect(notified == 1)
        #expect(seen == start + 1)
    }

    @Test func copyingDoesNotReadTheClipboard() {
        let platform = HeadlessPlatform(), clipboard = FakeClipboard()
        platform.pasteboard = clipboard
        Platforms.current = platform
        clipboard.externalCopy([.text("from elsewhere")])
        var removed: [String]?
        let observer = NotificationCenter.default.addObserver(forName: UIPasteboard.changedNotification, object: nil, queue: nil) { note in
            removed = note.userInfo?[UIPasteboard.changedTypesRemovedUserInfoKey] as? [String]
        }
        defer { NotificationCenter.default.removeObserver(observer) }
        UIPasteboard.general.string = "mine"
        UIPasteboard.general.url = URL(string: "https://example.com")
        #expect(clipboard.reads == 0)
        #expect(removed == [UIPasteboard._textType])
    }

    @Test func textThatIsALinkReadsAsAURL() {
        let platform = HeadlessPlatform(), clipboard = FakeClipboard()
        platform.pasteboard = clipboard
        Platforms.current = platform
        clipboard.externalCopy([.text("https://swift.org"), .text("not a link"), .text("two words.com")])
        #expect(UIPasteboard.general.urls == [URL(string: "https://swift.org")!])
        #expect(UIPasteboard.general.hasURLs)
        #expect(UIPasteboard.general.items.first?[UIPasteboard._textType] as? String == "https://swift.org")
    }

    @Test func withoutAServiceThePasteboardStaysInTheProcess() {
        Platforms.current = HeadlessPlatform()
        let board = UIPasteboard.general
        board.string = "local"
        #expect(board.string == "local")
        #expect(board.hasStrings)
        board.items = [[UIPasteboard._textType: "one"], [UIPasteboard._urlType: URL(string: "https://a.b")!]]
        #expect(board.string == "one")
        #expect(board.urls == [URL(string: "https://a.b")!])
        #expect(board.contains(pasteboardTypes: [UIPasteboard._textType]))
        board.string = nil
        #expect(!board.hasStrings)
    }

    @Test func namedPasteboardsShareTheirContents() throws {
        let name = UIPasteboard.Name("tests.shared")
        let first = try #require(UIPasteboard(name: name, create: true))
        first.string = "shared"
        let second = try #require(UIPasteboard(name: name, create: false))
        #expect(second.string == "shared")
        #expect(!second.isPersistent)
        UIPasteboard.remove(withName: name)
        #expect(UIPasteboard(name: name, create: false) == nil)
        #expect(UIPasteboard.withUniqueName().name != UIPasteboard.withUniqueName().name)
    }

    @Test func imagesAreUnsupported() {
        Platforms.current = HeadlessPlatform()
        #expect(UIPasteboard.general.image == nil)
        #expect(!UIPasteboard.general.hasImages)
    }
}
}
