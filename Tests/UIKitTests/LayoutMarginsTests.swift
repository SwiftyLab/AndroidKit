import Foundation
import Testing
@testable import UIKit

/// A plain view controller for the margin tests.
@MainActor private final class MarginsScreen: UIViewController {}

/// Lays a regular width on its only child, standing in for a tablet.
@MainActor private final class RegularWidth: UIViewController {
    let child: UIViewController
    init(_ child: UIViewController) {
        self.child = child
        super.init(nibName: nil, bundle: nil)
        addChild(child)
        setOverrideTraitCollection(UITraitCollection(horizontalSizeClass: .regular), forChild: child)
        child.didMove(toParent: self)
    }
    required init?(coder: NSCoder) { fatalError() }
    override func viewDidLoad() {
        child.view.frame = view.bounds
        child.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.addSubview(child.view)
    }
}

extension SharedStateTests {
/// Layout margins as iOS 27 gives them (numbers measured on the iOS simulator): zero by default, at least the
/// view controller's system minimum (16 points at the sides in compact widths, 20 in regular ones) on its root
/// view, and handed down to subviews that preserve their superview's margins.
@MainActor @Suite(.serialized) struct LayoutMarginsTests {
    private func window(_ controller: UIViewController, width: CGFloat = 411, height: CGFloat = 800) -> UIWindow {
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: width, height: height))
        window.rootViewController = controller
        window.makeKeyAndVisible()
        window.layoutIfNeeded()
        return window
    }

    @Test func viewsStartWithoutMargins() {
        #expect(UIView().layoutMargins == .zero)
        #expect(UIView(frame: CGRect(x: 0, y: 0, width: 100, height: 100)).directionalLayoutMargins == .zero)
        #expect(UIStackView().layoutMargins == .zero)
        #expect(UIScrollView().layoutMargins == .zero)
    }

    @Test func rootViewKeepsTheSystemMinimum() {
        let screen = MarginsScreen()
        let w = window(screen)
        let view = screen.view!
        let safe = view.safeAreaInsets
        #expect(screen.systemMinimumLayoutMargins == NSDirectionalEdgeInsets(top: 0, leading: 16, bottom: 0, trailing: 16))
        #expect(view.layoutMargins == UIEdgeInsets(top: safe.top, left: 16, bottom: safe.bottom, right: 16))
        #expect(view.directionalLayoutMargins.leading == 16 && view.directionalLayoutMargins.trailing == 16)

        let pinned = UIView()
        pinned.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(pinned)
        NSLayoutConstraint.activate([
            pinned.leadingAnchor.constraint(equalTo: view.layoutMarginsGuide.leadingAnchor),
            pinned.trailingAnchor.constraint(equalTo: view.layoutMarginsGuide.trailingAnchor),
            pinned.topAnchor.constraint(equalTo: view.topAnchor, constant: 100),
            pinned.heightAnchor.constraint(equalToConstant: 10),
        ])
        w.layoutIfNeeded()
        #expect(pinned.frame == CGRect(x: 16, y: 100, width: 379, height: 10))

        // Smaller margins set on the root view are raised to the minimum; larger ones stay.
        view.directionalLayoutMargins = NSDirectionalEdgeInsets(top: 2, leading: 4, bottom: 2, trailing: 30)
        #expect(view.layoutMargins == UIEdgeInsets(top: 2 + safe.top, left: 16, bottom: 2 + safe.bottom, right: 30))
        w.layoutIfNeeded()
        #expect(pinned.frame == CGRect(x: 16, y: 100, width: 365, height: 10))

        // Without the minimum, the margins set apply.
        screen.viewRespectsSystemMinimumLayoutMargins = false
        #expect(view.layoutMargins.left == 4)
        w.layoutIfNeeded()
        #expect(pinned.frame.minX == 4)
        view.directionalLayoutMargins = NSDirectionalEdgeInsets(top: 8, leading: 8, bottom: 8, trailing: 8)
        w.layoutIfNeeded()
        #expect(pinned.frame == CGRect(x: 8, y: 100, width: 395, height: 10))
        screen.viewRespectsSystemMinimumLayoutMargins = true
        w.layoutIfNeeded()
        #expect(pinned.frame == CGRect(x: 16, y: 100, width: 379, height: 10))
    }

    @Test func rootViewWithoutTheMinimumHasNoSideMargins() {
        let screen = MarginsScreen()
        screen.viewRespectsSystemMinimumLayoutMargins = false
        _ = window(screen)
        #expect(screen.view.layoutMargins.left == 0)
        #expect(screen.view.layoutMargins.right == 0)
    }

    @Test func childControllersRootViewsKeepTheMinimum() {
        let parent = MarginsScreen()
        let child = MarginsScreen()
        let w = window(parent)
        parent.addChild(child)
        child.view.frame = CGRect(x: 0, y: 200, width: 300, height: 200)
        parent.view.addSubview(child.view)
        child.didMove(toParent: parent)
        w.layoutIfNeeded()
        #expect(child.view.layoutMargins == UIEdgeInsets(top: 0, left: 16, bottom: 0, right: 16))
    }

    @Test func regularWidthsHaveTwentyPointMinimums() {
        let inner = MarginsScreen()
        _ = window(RegularWidth(inner), width: 800)
        #expect(inner.traitCollection.horizontalSizeClass == .regular)
        #expect(inner.systemMinimumLayoutMargins.leading == 20)
        #expect(inner.view.layoutMargins.left == 20)
        #expect(inner.view.layoutMargins.right == 20)
    }

    @Test func preservedMarginsReachIntoSubviews() {
        let parent = UIView(frame: CGRect(x: 0, y: 0, width: 300, height: 200))
        parent.insetsLayoutMarginsFromSafeArea = false
        parent.layoutMargins = UIEdgeInsets(top: 20, left: 20, bottom: 20, right: 20)
        // (x, width) → (left, right) margins, as measured on iOS.
        let cases: [(CGFloat, CGFloat, CGFloat, CGFloat)] = [(0, 300, 20, 20), (5, 290, 15, 15), (12, 276, 8, 8), (25, 250, 0, 0), (0, 150, 20, 0)]
        for (x, width, left, right) in cases {
            let child = UIView(frame: CGRect(x: x, y: 0, width: width, height: 100))
            child.preservesSuperviewLayoutMargins = true
            parent.addSubview(child)
            #expect(child.layoutMargins == UIEdgeInsets(top: 20, left: left, bottom: 0, right: right))
            child.preservesSuperviewLayoutMargins = false
            #expect(child.layoutMargins == .zero)
            child.removeFromSuperview()
        }
        // The view's own margins count where they are larger.
        let child = UIView(frame: CGRect(x: 5, y: 5, width: 290, height: 190))
        child.preservesSuperviewLayoutMargins = true
        child.layoutMargins = UIEdgeInsets(top: 30, left: 2, bottom: 2, right: 2)
        parent.addSubview(child)
        #expect(child.layoutMargins == UIEdgeInsets(top: 30, left: 15, bottom: 15, right: 15))
    }

    @Test func preservedMarginsFollowTheRootViewsMinimum() {
        let screen = MarginsScreen()
        let w = window(screen)
        let card = UIView(), content = UIView()
        card.preservesSuperviewLayoutMargins = true
        for v in [card, content] { v.translatesAutoresizingMaskIntoConstraints = false }
        screen.view.addSubview(card)
        card.addSubview(content)
        NSLayoutConstraint.activate([
            card.leadingAnchor.constraint(equalTo: screen.view.leadingAnchor),
            card.trailingAnchor.constraint(equalTo: screen.view.trailingAnchor),
            card.topAnchor.constraint(equalTo: screen.view.topAnchor, constant: 200),
            card.heightAnchor.constraint(equalToConstant: 50),
            content.leadingAnchor.constraint(equalTo: card.layoutMarginsGuide.leadingAnchor),
            content.trailingAnchor.constraint(equalTo: card.layoutMarginsGuide.trailingAnchor),
            content.topAnchor.constraint(equalTo: card.topAnchor),
            content.bottomAnchor.constraint(equalTo: card.bottomAnchor),
        ])
        // One pass: the engine reads the margins the solved frames give.
        w.layoutIfNeeded()
        #expect(card.layoutMargins.left == 16)
        #expect(content.frame == CGRect(x: 16, y: 0, width: 379, height: 50))
        // Inset by 6, the card's margin is what the root's reaches into it.
        screen.view.constraints.first { $0.firstItem === card && $0.firstAttribute == .leading }?.constant = 6
        w.layoutIfNeeded()
        #expect(card.frame.minX == 6)
        #expect(card.layoutMargins.left == 10)
        #expect(content.frame.minX == 10)
    }

    @Test func marginChangesAreReported() {
        final class Watcher: UIView {
            var changes = 0
            override func layoutMarginsDidChange() { changes += 1 }
        }
        let parent = UIView(frame: CGRect(x: 0, y: 0, width: 300, height: 200))
        let child = Watcher(frame: CGRect(x: 0, y: 0, width: 100, height: 100))
        child.preservesSuperviewLayoutMargins = true
        parent.addSubview(child)
        _ = child.layoutMargins
        parent.layoutMargins = UIEdgeInsets(top: 10, left: 10, bottom: 10, right: 10)
        #expect(child.changes >= 1)
        #expect(child.layoutMargins.left == 10)
    }
}
}
