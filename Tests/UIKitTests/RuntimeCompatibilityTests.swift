// What `import UIKit` alone gives on iOS through Foundation and the ObjC runtime: Combine's `ObservableObject` and
// `@Published`, Observation's `@Observable`, key-value observing of a scroll view, and `responds(to:)` on views.
// This file imports nothing else on purpose. (`@testable`, as in the other suites: with a plain `import UIKit`,
// Swift Testing's cross-import overlay for Apple's CoreGraphics is looked for and not found.)
import Testing
@testable import UIKit

final class PublishingCounter: ObservableObject {
    @Published var count = 0
}

@Observable final class ObservedTitle {
    var title = "first"
}

/// Hears key-value observing notifications the way a UIKit subclass does on iOS, by overriding UIResponder's method.
final class KVOSizeWatchingView: UIView {
    var sizes: [CGSize] = []

    nonisolated override func observeValue(
        forKeyPath keyPath: String?, of object: Any?, change: [NSKeyValueChangeKey: Any]?, context: UnsafeMutableRawPointer?
    ) {
        guard keyPath == "contentSize", let size = change?[.newKey] as? CGSize else { return }
        MainActor.assumeIsolated { sizes.append(size) }
    }
}

/// An object that announces its `level` with `willChangeValue(forKey:)` and `didChangeValue(forKey:)`.
final class AnnouncingLevel: NSObject {
    var level = 1
    func set(_ value: Int) {
        willChangeValue(forKey: "level")
        level = value
        didChangeValue(forKey: "level")
    }
}

/// Records each notification's prior flag and old and new values.
final class KVOChangeRecordingView: UIView {
    var changes: [(prior: Bool, old: Int?, new: Int?)] = []

    nonisolated override func observeValue(
        forKeyPath keyPath: String?, of object: Any?, change: [NSKeyValueChangeKey: Any]?, context: UnsafeMutableRawPointer?
    ) {
        let entry = (prior: change?[.notificationIsPriorKey] as? Bool ?? false, old: change?[.oldKey] as? Int, new: change?[.newKey] as? Int)
        MainActor.assumeIsolated { changes.append(entry) }
    }
}

extension SharedStateTests {
@MainActor @Suite struct RuntimeCompatibilityTests {
    @Test func priorNotificationsAndOldValuesComeFromWillChange() {
        let object = AnnouncingLevel()
        let watcher = KVOChangeRecordingView()
        object.addObserver(watcher, forKeyPath: "level", options: [.old, .new, .prior], context: nil)
        object.set(5)
        #expect(watcher.changes.count == 2)
        #expect(watcher.changes.first?.prior == true && watcher.changes.first?.old == 1 && watcher.changes.first?.new == nil)
        #expect(watcher.changes.last?.prior == false && watcher.changes.last?.old == 1 && watcher.changes.last?.new == 5)
        object.removeObserver(watcher, forKeyPath: "level")
        // Without `.prior`, only the change, still with its old value.
        let plain = KVOChangeRecordingView()
        object.addObserver(plain, forKeyPath: "level", options: [.old], context: nil)
        object.set(7)
        #expect(plain.changes.count == 1)
        #expect(plain.changes.first?.old == 5 && plain.changes.first?.prior == false)
        object.removeObserver(plain, forKeyPath: "level")
    }

    @Test func combineAndObservationComeWithUIKit() {
        let model = PublishingCounter()
        var changes = 0
        let cancellable = model.objectWillChange.sink { changes += 1 }
        model.count = 3
        #expect(changes == 1)
        cancellable.cancel()

        let titled = ObservedTitle()
        var observed = false
        withObservationTracking { _ = titled.title } onChange: { observed = true }
        titled.title = "second"
        #expect(observed)
    }

    @Test func observeContentOffset() {
        let scrollView = UIScrollView(frame: CGRect(x: 0, y: 0, width: 100, height: 100))
        scrollView.contentSize = CGSize(width: 100, height: 1000)
        var deltas: [CGFloat] = []
        let observation = scrollView.observe(\.contentOffset, options: [.old, .new]) { view, change in
            guard let old = change.oldValue, let new = change.newValue else { return }
            #expect(view === scrollView)
            deltas.append(new.y - old.y)
        }
        scrollView.contentOffset = CGPoint(x: 0, y: 40)
        scrollView.contentOffset = CGPoint(x: 0, y: 40)
        scrollView.setContentOffset(CGPoint(x: 0, y: 100), animated: false)
        scrollView.contentSize = CGSize(width: 100, height: 2000)  // the offset is the same: not reported
        #expect(deltas == [40, 60])
        observation.invalidate()
        scrollView.contentOffset = .zero
        #expect(deltas == [40, 60])
    }

    @Test func addObserverForContentSize() {
        let tableView = UITableView(frame: CGRect(x: 0, y: 0, width: 100, height: 100))
        let watcher = KVOSizeWatchingView()
        tableView.addObserver(watcher, forKeyPath: "contentSize", options: [.new], context: nil)
        tableView.contentSize = CGSize(width: 100, height: 640)
        #expect(watcher.sizes.last == CGSize(width: 100, height: 640))
        tableView.removeObserver(watcher, forKeyPath: "contentSize")
        let count = watcher.sizes.count
        tableView.contentSize = CGSize(width: 100, height: 700)
        #expect(watcher.sizes.count == count)
    }

    @Test func viewsRespondToTheirGetters() {
        let cell = UICollectionViewCell(frame: .zero)
        let views: [UIView] = [cell, UITableViewCell(style: .default, reuseIdentifier: nil), UIView()]
        let contentView = Selector("contentView")
        #expect(views.map { $0.responds(to: contentView) } == [true, true, false])
        #expect(cell.contentView.superview === cell)
        #expect(UIScrollView().responds(to: Selector("contentOffset")))
    }
}
}
