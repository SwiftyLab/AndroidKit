import Foundation
import UIKit
import UIKitPlatform

// A web view's history, read from the Android web view's back-forward list.

/// A page in a web view's history.
@preconcurrency @MainActor open class WKBackForwardListItem: NSObject {
    open private(set) var url: URL
    /// The URL first asked for, before any redirect.
    open private(set) var initialURL: URL
    open fileprivate(set) var title: String?

    init(url: URL, initialURL: URL, title: String?) {
        self.url = url
        self.initialURL = initialURL
        self.title = title
        super.init()
    }
}

/// The pages a web view can go back and forward to. It reads the Android web view's history each time it's asked,
/// and gives the same item for a page that's still in the same place in it.
@preconcurrency @MainActor open class WKBackForwardList: NSObject {
    private weak var webView: WKWebView?
    /// The items handed out, by position, with the entry each was made for.
    private var made: [Int: (entry: WebHistoryEntry, item: WKBackForwardListItem)] = [:]

    init(webView: WKWebView) {
        self.webView = webView
        super.init()
    }

    private var history: WebHistory { webView?._history ?? WebHistory() }

    private func item(_ index: Int, in history: WebHistory) -> WKBackForwardListItem? {
        guard history.entries.indices.contains(index) else { return nil }
        let entry = history.entries[index]
        if let known = made[index], known.entry.url == entry.url, known.entry.originalURL == entry.originalURL {
            known.item.title = entry.title
            return known.item
        }
        guard let url = URL(string: entry.url) else { return nil }
        let item = WKBackForwardListItem(url: url, initialURL: URL(string: entry.originalURL) ?? url, title: entry.title)
        made[index] = (entry, item)
        return item
    }

    open var currentItem: WKBackForwardListItem? {
        let history = history
        return item(history.currentIndex, in: history)
    }

    open var backItem: WKBackForwardListItem? { item(at: -1) }
    open var forwardItem: WKBackForwardListItem? { item(at: 1) }

    /// The item `index` places from the current one: negative back, positive forward, 0 the current one.
    open func item(at index: Int) -> WKBackForwardListItem? {
        let history = history
        guard history.currentIndex >= 0 else { return nil }
        return item(history.currentIndex + index, in: history)
    }

    /// The pages behind the current one, oldest first.
    open var backList: [WKBackForwardListItem] {
        let history = history
        guard history.currentIndex > 0 else { return [] }
        return (0..<history.currentIndex).compactMap { item($0, in: history) }
    }

    /// The pages ahead of the current one, nearest first.
    open var forwardList: [WKBackForwardListItem] {
        let history = history
        guard history.currentIndex >= 0, history.currentIndex + 1 < history.entries.count else { return [] }
        return (history.currentIndex + 1..<history.entries.count).compactMap { item($0, in: history) }
    }

    /// How many steps from the current page `item` is, nil when it's no longer in the history.
    func _steps(to target: WKBackForwardListItem) -> Int? {
        let history = history
        guard history.currentIndex >= 0 else { return nil }
        for index in history.entries.indices where item(index, in: history) === target {
            return index - history.currentIndex
        }
        return nil
    }
}
