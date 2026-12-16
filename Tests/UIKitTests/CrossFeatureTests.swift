import Testing
import UIKitPlatform
@testable import UIKit

extension SharedStateTests {
/// How the features built separately work together: animations, menus, the back chain and the bars.
@MainActor @Suite(.serialized) struct CrossFeatureTests {
    let platform = HeadlessPlatform()
    let app = UIApplication()

    private func install() {
        Platforms.current = platform
        useTestFonts()
        _MenuPresentation.dismissAll(animated: false)
        for p in _MenuPresentation.active { p.removeFromSuperview() }
        _MenuPresentation.active = []
    }

    private func window(_ root: UIViewController? = nil) -> UIWindow {
        let w = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 800))
        w.rootViewController = root
        w.isHidden = false
        w.layoutIfNeeded()
        return w
    }

    @Test func animationsEndOnTimeWithoutFrames() async throws {
        install()
        let w = window()
        let view = UIView(frame: CGRect(x: 0, y: 0, width: 100, height: 100))
        w.addSubview(view)
        var finished: Bool?
        UIView.animate(withDuration: 0.1, animations: { view.alpha = 0.5 }) { finished = $0 }
        // Touches skip a view while its animation runs, as on iOS...
        #expect(w.hitTest(CGPoint(x: 50, y: 50), with: nil) !== view)
        try await Task.sleep(for: .milliseconds(500))
        // ...and the animation ends on the wall clock when no frames come, completing the block.
        #expect(finished == true)
        #expect(view.layer.animationKeys() == nil)
        #expect(w.hitTest(CGPoint(x: 50, y: 50), with: nil) === view)
        w.isHidden = true
    }

    @Test func backClosesAMenuThenThePresentationThenPops() async throws {
        install()
        let root = UIViewController(), second = UIViewController()
        let nav = UINavigationController(rootViewController: root)
        nav.pushViewController(second, animated: false)
        let w = window(nav)
        let shown = UIViewController()
        nav.present(shown, animated: false)
        let button = UIButton(type: .system)
        button.frame = CGRect(x: 20, y: 200, width: 100, height: 44)
        button.menu = UIMenu(children: [UIAction(title: "One") { _ in }])
        button.showsMenuAsPrimaryAction = true
        shown.view.addSubview(button)
        #expect(button._presentMenuAsPrimaryAction())
        #expect(_MenuPresentation.active.contains { !$0.isDismissing })

        // Back closes the menu first, leaving the presentation and the stack.
        #expect(_AppHost._handleBack(root: nav))
        #expect(!_MenuPresentation.active.contains { !$0.isDismissing })
        #expect(nav.presentedViewController === shown)
        // Then the presented controller.
        #expect(_AppHost._handleBack(root: nav))
        try await Task.sleep(for: .milliseconds(700))
        #expect(nav.presentedViewController == nil)
        #expect(nav.viewControllers.count == 2)
        // Then the navigation stack, and then nothing is left for the app.
        #expect(_AppHost._handleBack(root: nav))
        try await Task.sleep(for: .milliseconds(700))
        #expect(nav.viewControllers == [root])
        #expect(!_AppHost._handleBack(root: nav))
        w.isHidden = true
    }

    @Test func aBarButtonItemsMenuOpensFromTheNavigationBar() throws {
        install()
        let root = UIViewController()
        var chosen: [String] = []
        var sender: Any?
        let item = UIBarButtonItem(title: "Sort", menu: UIMenu(children: [
            UIAction(title: "Name") { action in
                chosen.append("Name")
                sender = action.sender
            },
        ]))
        root.navigationItem.rightBarButtonItem = item
        let nav = UINavigationController(rootViewController: root)
        let w = window(nav)
        w.layoutIfNeeded()
        let frame = try #require(item.frame(in: w))
        let d = ScrollTouchDriver(window: w)
        d.tap(CGPoint(x: frame.midX, y: frame.midY))
        let menu = try #require(_MenuPresentation.active.last { !$0.isDismissing })
        // The menu's action runs when chosen, with no warning about menus being unsupported.
        w.layoutIfNeeded()
        func row(_ v: UIView) -> _MenuRowView? {
            if let r = v as? _MenuRowView, r.entry.title == "Name" { return r }
            return v.subviews.lazy.compactMap(row).first
        }
        let r = try #require(row(menu))
        let f = r.convert(r.bounds, to: w)
        d.time += 1
        d.tap(CGPoint(x: f.midX, y: f.midY))
        #expect(chosen == ["Name"])
        // The item is the action's sender, not the button that shows it.
        #expect(sender as AnyObject? === item)
        #expect(!platform.logs.contains { $0.1.contains("not implemented") })
        w.isHidden = true
    }

    @Test func aPopUpMenuAccessoryShowsItsMenuAndReportsTheChoice() throws {
        install()
        let w = window()
        let a = UIAction(title: "A") { _ in }, b = UIAction(title: "B") { _ in }
        a.state = .on
        var changes: [String] = []
        let accessory = UICellAccessory.popUpMenu(UIMenu(children: [a, b])) { menu in
            changes.append(menu.children.compactMap { ($0 as? UIAction).flatMap { $0.state == .on ? $0.title : nil } }.joined())
        }
        let view = _UICellAccessoryView(accessory: accessory)
        view.frame = CGRect(x: 300, y: 100, width: 44, height: 44)
        w.addSubview(view)
        let d = ScrollTouchDriver(window: w)
        d.tap(CGPoint(x: 322, y: 122))
        let menu = try #require(_MenuPresentation.active.last { !$0.isDismissing })
        w.layoutIfNeeded()
        func row(_ v: UIView) -> _MenuRowView? {
            if let r = v as? _MenuRowView, r.entry.title == "B" { return r }
            return v.subviews.lazy.compactMap(row).first
        }
        let r = try #require(row(menu))
        let f = r.convert(r.bounds, to: w)
        d.time += 1
        d.tap(CGPoint(x: f.midX, y: f.midY))
        #expect(a.state == .off && b.state == .on)
        #expect(changes == ["B"])
        w.isHidden = true
    }
}
}
