import Foundation
import Testing
@testable import UIKit

extension SharedStateTests {
@MainActor @Suite struct NavigationJourneyTests {
    private func mount(_ controller: UIViewController) -> UIWindow {
        useTestFonts()
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 800))
        window.isHidden = false
        window.rootViewController = controller
        window.layoutIfNeeded()
        return window
    }

    @Test func nestedPresentationChangesTheVisibleScreenWithoutChangingTheStack() {
        final class Header: UINavigationBar {}
        final class Footer: UIToolbar {}
        let nav = UINavigationController(navigationBarClass: Header.self, toolbarClass: Footer.self)
        let first = UIViewController(), second = UIViewController()
        nav.viewControllers = [first, second]
        let window = mount(nav)
        defer { window.isHidden = true }
        #expect(nav.navigationBar is Header && nav.toolbar is Footer)
        #expect(nav.visibleViewController === second && nav.interactivePopGestureRecognizer?.view === nav.view)
        let sheet = UIViewController(), alert = UIViewController()
        second.present(sheet, animated: false)
        #expect(nav.visibleViewController === sheet)
        sheet.present(alert, animated: false)
        #expect(nav.visibleViewController === alert && nav.topViewController === second)
        alert.dismiss(animated: false)
        #expect(nav.visibleViewController === sheet)
        sheet.dismiss(animated: false)
        #expect(nav.visibleViewController === second && nav.viewControllers == [first, second])
        nav.viewControllers = [first]
        #expect(nav.visibleViewController === first && second.parent == nil)
    }

    @Test func barGesturesAndKeyboardOnlyHideTheToolbarWhenThereAreActions() {
        let root = UIViewController()
        let nav = UINavigationController(rootViewController: root)
        nav.setToolbarHidden(false, animated: false)
        let window = mount(nav)
        defer { window.isHidden = true }
        let driver = ScrollTouchDriver(window: window)
        nav.hidesBarsOnTap = true
        #expect(nav.barHideOnTapGestureRecognizer.isEnabled)
        driver.tap(CGPoint(x: 200, y: 400))
        #expect(nav.isNavigationBarHidden && !nav.isToolbarHidden)
        nav.hidesBarsOnTap = false
        nav.setNavigationBarHidden(false, animated: false)
        let add = UIBarButtonItem(barButtonSystemItem: .add, target: nil, action: nil)
        root.setToolbarItems([.flexibleSpace(), add], animated: false)
        #expect(nav.toolbar.items?.last === add)
        nav.hidesBarsOnSwipe = true
        #expect(nav.barHideOnSwipeGestureRecognizer.isEnabled)
        driver.drag(from: CGPoint(x: 200, y: 450), to: CGPoint(x: 200, y: 280))
        #expect(nav.isNavigationBarHidden && nav.isToolbarHidden)
        driver.drag(from: CGPoint(x: 200, y: 280), to: CGPoint(x: 200, y: 450))
        #expect(!nav.isNavigationBarHidden && !nav.isToolbarHidden)
        nav.hidesBarsOnSwipe = false
        nav.hidesBarsWhenKeyboardAppears = true
        NotificationCenter.default.post(name: UIResponder.keyboardWillShowNotification, object: nil)
        #expect(nav.isNavigationBarHidden && nav.isToolbarHidden)
        nav.hidesBarsWhenKeyboardAppears = false
        nav.traitOverrides.verticalSizeClass = .regular
        _TraitChanges.visit(window, nil)
        nav.hidesBarsWhenVerticallyCompact = true
        #expect(!nav.isNavigationBarHidden && !nav.isToolbarHidden)
        nav.traitOverrides.verticalSizeClass = .compact
        _TraitChanges.visit(window, nil)
        #expect(nav.isNavigationBarHidden && nav.isToolbarHidden)
    }

    @Test func aRejectedStackReplacementRestoresParentsAndBarItems() {
        final class Animator: NSObject, UINavigationControllerDelegate, UIViewControllerAnimatedTransitioning {
            var operations: [UINavigationController.Operation] = []
            var finished: [Bool] = []
            func navigationController(_ navigationController: UINavigationController,
                                      animationControllerFor operation: UINavigationController.Operation,
                                      from fromVC: UIViewController, to toVC: UIViewController) -> (any UIViewControllerAnimatedTransitioning)? {
                operations.append(operation)
                return self
            }
            func transitionDuration(using context: (any UIViewControllerContextTransitioning)?) -> TimeInterval { 0 }
            func animateTransition(using context: any UIViewControllerContextTransitioning) {
                if let next = context.view(forKey: .to) { context.containerView.addSubview(next) }
                context.completeTransition(false)
            }
            func animationEnded(_ completed: Bool) { finished.append(completed) }
        }
        let first = UIViewController(), second = UIViewController(), incoming = UIViewController()
        let nav = UINavigationController(rootViewController: first)
        nav.pushViewController(second, animated: false)
        let window = mount(nav)
        defer { window.isHidden = true }
        let animator = Animator()
        nav.delegate = animator
        nav.setViewControllers([incoming], animated: true)
        #expect(animator.operations == [.push] && animator.finished == [false])
        #expect(incoming.parent == nil && incoming.view.window == nil)
        #expect(nav.viewControllers == [first, second] && nav.children == [first, second])
        #expect(nav.navigationBar.topItem === second.navigationItem && nav.navigationBar.backItem === first.navigationItem)
        #expect(second.view.window === window)
        nav.popToRootViewController(animated: true)
        #expect(animator.operations == [.push, .pop] && animator.finished == [false, false])
        #expect(nav.topViewController === second && second.navigationController === nav)
    }

    @Test func standaloneBarVetoesBackThenHonorsACustomBackAction() throws {
        final class Delegate: NSObject, UINavigationBarDelegate {
            var allow = false
            var popped: [UINavigationItem] = []
            func navigationBar(_ navigationBar: UINavigationBar, shouldPop item: UINavigationItem) -> Bool { allow }
            func navigationBar(_ navigationBar: UINavigationBar, didPop item: UINavigationItem) { popped.append(item) }
        }
        let host = UIViewController()
        let window = mount(host)
        defer { window.isHidden = true }
        let bar = UINavigationBar(frame: CGRect(x: 0, y: 40, width: 400, height: 44))
        host.view.addSubview(bar)
        let delegate = Delegate()
        bar.delegate = delegate
        let first = UINavigationItem(title: "Files"), second = UINavigationItem(title: "Draft")
        bar.setItems([first, second], animated: false)
        bar.layoutIfNeeded()
        #expect(bar.sizeThatFits(bar.bounds.size).height == bar.intrinsicContentSize.height)
        let driver = ScrollTouchDriver(window: window)
        let back = CGPoint(x: 20, y: 62)
        driver.tap(back)
        #expect(bar.topItem === second && delegate.popped.isEmpty)
        var sender: Any?
        second.backAction = UIAction { sender = $0.sender }
        delegate.allow = true
        bar.layoutIfNeeded()
        driver.tap(back)
        #expect(sender as? UINavigationBar === bar && bar.topItem === second)
        second.backAction = nil
        bar.layoutIfNeeded()
        driver.tap(back)
        #expect(delegate.popped == [second] && bar.topItem === first && bar.backItem == nil)
    }

    @Test func barItemUpdatesReplaceSubtitleViewsAndCopyTheCompactAppearance() {
        let root = UIViewController()
        let nav = UINavigationController(rootViewController: root)
        let window = mount(nav)
        defer { window.isHidden = true }
        let item = root.navigationItem
        let bar = nav.navigationBar
        let subtitle = UILabel(), expanded = UILabel()
        subtitle.text = "Updated"
        expanded.text = "Edited today"
        item.attributedTitle = AttributedString("Diary")
        item.attributedSubtitle = AttributedString("This week")
        item.largeTitle = "Journal"
        item.largeAttributedSubtitle = AttributedString("Past week")
        item.prompt = "Choose a day"
        item.subtitleView = subtitle
        item.largeSubtitleView = expanded
        item.largeTitleDisplayMode = .always
        bar.prefersLargeTitles = true
        let left = UIBarButtonItem(barButtonSystemItem: .add, target: nil, action: nil)
        let right = UIBarButtonItem(barButtonSystemItem: .edit, target: nil, action: nil)
        item.setHidesBackButton(true, animated: false)
        item.setLeftBarButton(left, animated: false)
        item.setRightBarButtonItems([.fixedSpace(8), right], animated: false)
        let appearance = UINavigationBarAppearance()
        appearance.backgroundColor = .blue
        item.compactAppearance = appearance
        item.compactScrollEdgeAppearance = appearance
        appearance.backgroundColor = .red
        window.layoutIfNeeded()
        #expect(item.compactAppearance?.backgroundColor == .blue && item.compactScrollEdgeAppearance?.backgroundColor == .blue)
        #expect(subtitle.isDescendant(of: bar) && expanded.isDescendant(of: bar))
        #expect(left.frame(in: bar) != nil && right.frame(in: bar) != nil)
        item.setLeftBarButtonItems(nil, animated: false)
        item.subtitleView = nil
        item.largeSubtitleView = nil
        window.layoutIfNeeded()
        #expect(subtitle.superview == nil && expanded.superview == nil)
        #expect(item.leftBarButtonItem == nil && right.frame(in: bar) != nil)
        let search = UISearchController(searchResultsController: nil)
        item.searchController = search
        let button = item.searchBarPlacementBarButtonItem
        #expect(item.searchBarPlacementBarButtonItem === button && item.searchBarPlacement == .stacked)
        button.primaryAction?._perform(sender: button)
        #expect(search.isActive)
        search.isActive = false
    }
}
}
