import Foundation
import Testing
@testable import QuartzCore
@testable import UIKit

// What UIKit lets go of once an app is done with it, as iOS does: dismissed and popped controllers, removed
// children, lists and their cells, and the targets of controls, gestures and display links. Each test keeps only weak
// references and waits, with a deadline, for them to clear: a reference that never clears is a leak an app would
// have on Android only. Closures an object keeps capture it weakly, as an iOS app must: a strong capture is a cycle
// on iOS too.

@MainActor private func released(_ objects: @autoclosure () -> [AnyObject?], within seconds: Double = 3) async -> Bool {
    let deadline = ContinuousClock.now + .seconds(seconds)
    while objects().contains(where: { $0 != nil }) {
        guard ContinuousClock.now < deadline else { return false }
        try? await Task.sleep(for: .milliseconds(10))
    }
    return true
}

@MainActor private final class Target: NSObject, @preconcurrency SelectorPerforming {
    var calls = 0
    func perform(_ selector: Selector, with object: Any?) { calls += 1 }
}

extension SharedStateTests {
    @MainActor @Suite struct ReleasedAfterUseTests {
        private func shownWindow() -> (UIWindow, UIViewController) {
            let root = UIViewController()
            let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 800))
            window.rootViewController = root
            window.isHidden = false
            window.layoutIfNeeded()
            return (window, root)
        }

        @Test func aDismissedControllerIsReleased() async throws {
            let (window, root) = shownWindow()
            defer { window.isHidden = true }
            weak var gone: UIViewController?
            weak var goneView: UIView?
            do {
                let sheet = UIViewController()
                gone = sheet
                goneView = sheet.view
                root.present(sheet, animated: false)
            }
            let deadline = ContinuousClock.now + .seconds(3)
            while root.presentedViewController == nil && ContinuousClock.now < deadline { try await Task.sleep(for: .milliseconds(10)) }
            #expect(root.presentedViewController === gone)
            root.dismiss(animated: false)
            #expect(await released([gone, goneView]))
        }

        @Test func anAlertAndTheActionsCapturingItAreReleased() async throws {
            let (window, root) = shownWindow()
            defer { window.isHidden = true }
            weak var gone: UIAlertController?
            do {
                let alert = UIAlertController(title: "Leave?", message: nil, preferredStyle: .alert)
                alert.addAction(UIAlertAction(title: "Stay", style: .cancel) { [weak alert] _ in _ = alert?.title })
                gone = alert
                root.present(alert, animated: false)
            }
            let deadline = ContinuousClock.now + .seconds(3)
            while root.presentedViewController == nil && ContinuousClock.now < deadline { try await Task.sleep(for: .milliseconds(10)) }
            root.dismiss(animated: false)
            #expect(await released([gone]))
        }

        @Test func aPoppedControllerIsReleased() async {
            let (window, _) = shownWindow()
            defer { window.isHidden = true }
            let navigation = UINavigationController(rootViewController: UIViewController())
            window.rootViewController = navigation
            window.layoutIfNeeded()
            weak var gone: UIViewController?
            do {
                let detail = UIViewController()
                detail.navigationItem.rightBarButtonItem = UIBarButtonItem(systemItem: .done, primaryAction: UIAction { [weak detail] _ in _ = detail?.title })
                gone = detail
                navigation.pushViewController(detail, animated: false)
            }
            window.layoutIfNeeded()
            #expect(navigation.topViewController === gone)
            navigation.popViewController(animated: false)
            window.layoutIfNeeded()
            #expect(await released([gone]))
        }

        @Test func aWholeNavigationStackGoesWithItsWindow() async {
            weak var goneWindow: UIWindow?
            weak var goneNavigation: UINavigationController?
            weak var goneTop: UIViewController?
            do {
                let (window, _) = shownWindow()
                let navigation = UINavigationController(rootViewController: UIViewController())
                let top = UIViewController()
                navigation.pushViewController(top, animated: false)
                window.rootViewController = navigation
                window.layoutIfNeeded()
                goneWindow = window
                goneNavigation = navigation
                goneTop = top
                window.isHidden = true
            }
            #expect(await released([goneWindow, goneNavigation, goneTop]))
        }

        @Test func aRemovedChildIsReleased() async {
            let (window, root) = shownWindow()
            defer { window.isHidden = true }
            weak var gone: UIViewController?
            do {
                let child = UIViewController()
                gone = child
                root.addChild(child)
                root.view.addSubview(child.view)
                child.didMove(toParent: root)
                child.willMove(toParent: nil)
                child.view.removeFromSuperview()
                child.removeFromParent()
            }
            #expect(await released([gone]))
        }

        @Test func aTableAndItsCellsAreReleasedWithTheirDataSource() async {
            let (window, root) = shownWindow()
            defer { window.isHidden = true }
            weak var goneTable: UITableView?
            weak var goneCell: UITableViewCell?
            weak var goneSource: UITableViewDiffableDataSource<Int, String>?
            do {
                let table = UITableView(frame: root.view.bounds)
                table.register(UITableViewCell.self, forCellReuseIdentifier: "row")
                let source = UITableViewDiffableDataSource<Int, String>(tableView: table) { table, indexPath, item in
                    let cell = table.dequeueReusableCell(withIdentifier: "row", for: indexPath)
                    cell.textLabel?.text = item
                    return cell
                }
                var snapshot = NSDiffableDataSourceSnapshot<Int, String>()
                snapshot.appendSections([0])
                snapshot.appendItems((0..<40).map { "row \($0)" })
                source.apply(snapshot, animatingDifferences: false, completion: nil)
                root.view.addSubview(table)
                table.layoutIfNeeded()
                table.contentOffset.y = 600
                table.layoutIfNeeded()
                #expect(!table.visibleCells.isEmpty)
                goneTable = table
                goneCell = table.visibleCells.first
                goneSource = source
                table.removeFromSuperview()
            }
            #expect(await released([goneTable, goneCell, goneSource]))
        }

        @Test func aCollectionViewAndItsCellsAreReleased() async {
            let (window, root) = shownWindow()
            defer { window.isHidden = true }
            weak var goneGrid: UICollectionView?
            weak var goneCell: UICollectionViewCell?
            do {
                let layout = UICollectionViewCompositionalLayout.list(using: UICollectionLayoutListConfiguration(appearance: .plain))
                let grid = UICollectionView(frame: root.view.bounds, collectionViewLayout: layout)
                let registration = UICollectionView.CellRegistration<UICollectionViewListCell, String> { cell, _, item in
                    var content = cell.defaultContentConfiguration()
                    content.text = item
                    cell.contentConfiguration = content
                }
                let source = UICollectionViewDiffableDataSource<Int, String>(collectionView: grid) { grid, indexPath, item in
                    grid.dequeueConfiguredReusableCell(using: registration, for: indexPath, item: item)
                }
                var snapshot = NSDiffableDataSourceSnapshot<Int, String>()
                snapshot.appendSections([0])
                snapshot.appendItems((0..<30).map { "item \($0)" })
                source.apply(snapshot, animatingDifferences: false, completion: nil)
                root.view.addSubview(grid)
                grid.layoutIfNeeded()
                #expect(!grid.visibleCells.isEmpty)
                goneGrid = grid
                goneCell = grid.visibleCells.first
                grid.removeFromSuperview()
            }
            #expect(await released([goneGrid, goneCell]))
        }

        @Test func controlsAndGesturesDontKeepTheirTargets() async {
            let previous = UIApplication._shared
            UIApplication._shared = UIApplication()
            defer { UIApplication._shared = previous }
            let (window, root) = shownWindow()
            defer { window.isHidden = true }
            let button = UIButton(type: .system)
            let view = UIView(frame: CGRect(x: 0, y: 0, width: 50, height: 50))
            root.view.addSubview(button)
            root.view.addSubview(view)
            weak var goneTarget: Target?
            weak var goneRecognizerTarget: Target?
            do {
                let target = Target(), recognizerTarget = Target()
                goneTarget = target
                goneRecognizerTarget = recognizerTarget
                button.addTarget(target, action: "fire", for: .touchUpInside)
                view.addGestureRecognizer(UITapGestureRecognizer(target: recognizerTarget, action: "fire"))
            }
            // As on iOS, neither holds its target: they're gone as soon as the app lets go of them.
            #expect(await released([goneTarget, goneRecognizerTarget]))
            // A control whose target is gone sends its action to nobody, rather than to a dangling target.
            button.sendActions(for: .touchUpInside)
        }

        @Test func aRemovedViewReleasesItsRecognizersAndActions() async {
            let (window, root) = shownWindow()
            defer { window.isHidden = true }
            weak var goneView: UIView?
            weak var goneRecognizer: UIGestureRecognizer?
            weak var goneControl: UIControl?
            do {
                let view = UIView(frame: CGRect(x: 0, y: 0, width: 50, height: 50))
                let recognizer = UIPanGestureRecognizer()
                view.addGestureRecognizer(recognizer)
                let toggle = UISwitch()
                toggle.addAction(UIAction { [weak view] _ in view?.alpha = 0.5 }, for: .valueChanged)
                view.addSubview(toggle)
                root.view.addSubview(view)
                goneView = view
                goneRecognizer = recognizer
                goneControl = toggle
                view.removeFromSuperview()
            }
            #expect(await released([goneView, goneRecognizer, goneControl]))
        }

        @Test func aDisplayLinkHoldsItsTargetUntilInvalidated() async throws {
            weak var gone: Target?
            var link: CADisplayLink?
            do {
                let target = Target()
                gone = target
                link = CADisplayLink(target: target, selector: "fire")
                link?.add(to: .main, forMode: .common)
            }
            // As on iOS, a display link keeps its target while it runs.
            try await Task.sleep(for: .milliseconds(50))
            #expect(gone != nil)
            link?.invalidate()
            link = nil
            #expect(await released([gone]))
        }

        @Test func aFinishedAnimationReleasesTheViewsItMoved() async {
            let (window, root) = shownWindow()
            defer { window.isHidden = true }
            weak var gone: UIView?
            weak var goneAnimator: UIViewPropertyAnimator?
            do {
                let view = UIView(frame: CGRect(x: 0, y: 0, width: 20, height: 20))
                root.view.addSubview(view)
                let animator = UIViewPropertyAnimator(duration: 0.05, curve: .linear) { view.center.x += 100 }
                animator.addCompletion { [view] _ in view.removeFromSuperview() }
                animator.startAnimation()
                gone = view
                goneAnimator = animator
            }
            // Frames are stepped here (setup only), as the other animation tests do.
            let start = CACurrentMediaTime()
            for i in 1...12 {
                let time = start + Double(i) / 60
                CADisplayLink._tick(timestamp: time, duration: 1.0 / 60)
                CALayer._advanceAnimations(to: time)
            }
            #expect(await released([gone, goneAnimator], within: 5))
        }
    }
}
