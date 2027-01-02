import Foundation
import Testing
@testable import UIKit
@testable import UIKitPlatform

extension SharedStateTests {
/// How UIKit's own changes move in themes: the timing of controls, ripples, transitions, the stretch past a scroll view's
/// edge and flings.
@MainActor @Suite struct ThemeMotionTests {
    private func withWindow(_ theme: UITheme = .material, _ body: @MainActor (UIWindow, UIViewController) throws -> Void) rethrows {
        let app = UIApplication._shared ?? UIApplication(), savedShared = UIApplication._shared, windows = app._windows
        UIApplication._shared = app
        UITheme.current = theme
        defer {
            UITheme.current = .iOSCompatible
            app._windows = windows
            UIApplication._shared = savedShared
        }
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 800)), root = UIViewController()
        window.rootViewController = root
        window.makeKeyAndVisible()
        _TraitChanges.updateAll(fallback: nil)
        window.layoutIfNeeded()
        try body(window, root)
    }

    private func frame(at time: CFTimeInterval) {
        CALayer._advanceAnimations(to: time)
        // Blocks that had nothing to animate complete on the next turn.
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.002))
    }

    private func withoutMotion(_ body: () throws -> Void) rethrows {
        let saved = _AccessibilityState.current
        _AccessibilityState.settings.isReduceMotionEnabled = true
        defer { _AccessibilityState.settings = saved }
        try body()
    }

    // MARK: Values

    @Test func springsAreMaterials() {
        let spring = UITheme.material.motion.switch
        #expect(spring == .spring(stiffness: 1400, damping: 0.9) && spring.duration > 0.15 && spring.duration < 0.3)
        #expect(UITheme.iOS.motion.switch == .spring(duration: 0.3, damping: 0.82) && UITheme.iOS.motion.switch.duration == 0.3)
        #expect(UITheme.named("oneUI")?.motion ?? .material == .material)
    }

    @Test func pathCurvesJoin() {
        let points: [CGFloat] = [0.05, 0, 0.133333, 0.06, 0.166666, 0.4, 0.208333, 0.82, 0.25, 1]
        let curve = CAMediaTimingFunction._path(points)
        #expect(curve.evaluate(0) == 0 && curve.evaluate(1) == 1 && abs(curve.evaluate(0.166666) - 0.4) < 0.001)
        let values = (0...100).map { curve.evaluate(CGFloat($0) / 100) }
        #expect(zip(values, values.dropFirst()).allSatisfy { $0 <= $1 + 1e-6 } && values[30] > 0.8)
    }

    @Test func fileChangesMotion() throws {
        let json = """
        {"base": "Material", "motion": {
            "switch": {"stiffness": 800, "damping": 0.6}, "segment": {"duration": 0.2, "curve": [0.2, 0, 0, 1], "delay": 0.1},
            "segmentPress": {"duration": -1, "damping": 1}, "ripples": false, "overscroll": "bounce",
            "navigation": {"distance": 48}, "menu": {"enterScale": 0.5}}}
        """
        let theme = try JSONDecoder().decode(UITheme.self, from: Data(json.utf8))
        var motion = UITheme.material.motion
        motion.switch = .spring(stiffness: 800, damping: 0.6)
        motion.segment = .curve(duration: 0.2, 0.2, 0, 0, 1, delay: 0.1)
        motion.ripples = false
        motion.overscroll = .bounce
        motion.navigation.distance = 48
        motion.menu.enterScale = 0.5
        #expect(theme.motion == motion)
        #expect(try JSONDecoder().decode(UITheme.self, from: JSONEncoder().encode(theme)) == theme)
        for curve in ["[2, 0, 0, 1]", "[0, 0, 1]", "[]"] {
            #expect(throws: (any Error).self) { try JSONDecoder().decode(UITheme.Animation.self, from: Data("{\"duration\": 1, \"curve\": \(curve)}".utf8)) }
        }
    }

    @Test func appsAnimationsKeepTheirTiming() throws {
        try withWindow { window, _ in
            let view = UIView(frame: CGRect(x: 0, y: 0, width: 10, height: 10))
            window.addSubview(view)
            UIView.animate(withDuration: 0.7, delay: 0, options: .curveLinear) { view.alpha = 0 }
            let animation = try #require(view.layer.animation(forKey: "opacity"))
            #expect(animation.duration == 0.7 && animation.timingFunction?._isLinearForTests == true)
        }
    }

    // MARK: Ripples

    @Test func rippleSpreadsFromTheFinger() throws {
        try withWindow { window, root in
            let button = UIButton(configuration: .filled())
            button.frame = CGRect(x: 100, y: 100, width: 200, height: 40)
            root.view.addSubview(button)
            window.layoutIfNeeded()
            let ripple = try #require(button._stateLayer?._ripple)
            #expect(ripple.subviews.isEmpty && ripple.alpha == 0)

            let driver = ScrollTouchDriver(window: window), id = ScrollTouchDriver.newID(), start = CACurrentMediaTime()
            driver.send(id, .began, CGPoint(x: 120, y: 110))
            button.layoutIfNeeded()
            let circle = try #require(ripple.circle)
            let first = try #require(circle.layer.presentation())
            #expect(first.position.x >= 20 && first.position.x < 45 && first.position.y < 14 && first.frame.width < 170)
            #expect(circle.frame.width > 220 && circle.center == CGPoint(x: 100, y: 20) && ripple.clipsToBounds)
            // A quick tap: the circle goes on until it covers the button, and only then fades.
            driver.send(id, .ended, CGPoint(x: 120, y: 110))
            button.layoutIfNeeded()
            frame(at: start + 0.15)
            #expect(ripple.circle === circle && abs((ripple.layer.presentation()?.opacity ?? 0) - 0.1) < 0.001)
            frame(at: start + 0.3)
            #expect(ripple.circle === circle && ripple.alpha == 0)
            frame(at: start + 0.6)
            #expect(ripple.circle == nil && ripple.subviews.isEmpty && ripple.alpha == 0)

            // Without a finger it comes from the middle, and a cancelled press ends as another does.
            _Ripple.touch = nil
            button.isHighlighted = true
            button.layoutIfNeeded()
            let second = try #require(ripple.circle)
            #expect(second !== circle && abs((second.layer.presentation()?.position.x ?? 0) - 100) < 1)
            button.isHighlighted = false
            button.layoutIfNeeded()
            frame(at: CACurrentMediaTime() + 1)
            #expect(ripple.circle == nil)
        }
    }

    @Test func ripplesAreOnlyFadesWithoutMotionOrInOtherThemes() throws {
        var plain = UITheme.material
        plain.motion.ripples = false
        func check() throws {
            let button = UIButton(configuration: .filled())
            button.frame = CGRect(x: 100, y: 100, width: 200, height: 40)
            UIApplication._shared?._windows.last?.addSubview(button)
            button.layoutIfNeeded()
            let ripple = try #require(button._stateLayer?._ripple)
            button.isHighlighted = true
            button.layoutIfNeeded()
            #expect(ripple.circle == nil && ripple.backgroundColor != nil && abs(ripple.alpha - 0.1) < 1e-6)
        }
        try withWindow(plain) { _, _ in try check() }
        try withoutMotion { try withWindow { _, _ in try check() } }
    }

    /// Runs frames, half a second apart, until nothing moves.
    private func settle() {
        let start = CACurrentMediaTime()
        for i in 1...8 { frame(at: start + Double(i) / 2) }
    }

    @Test func rapidAndUnfinishedPressesLeaveNothing() throws {
        try withWindow { window, root in
            let button = UIButton(configuration: .filled())
            button.frame = CGRect(x: 100, y: 100, width: 200, height: 40)
            root.view.addSubview(button)
            window.layoutIfNeeded()
            let ripple = try #require(button._stateLayer?._ripple)
            @MainActor func press(_ isPressed: Bool) { button.isHighlighted = isPressed; button.layoutIfNeeded() }
            for _ in 0..<20 { press(true); press(false) }
            #expect(ripple.subviews.count == 1)
            settle()
            #expect(ripple.subviews.isEmpty && ripple.alpha == 0 && ripple.layer.animationKeys() == nil)

            // The theme changes while it's pressed.
            press(true)
            UITheme.current = .iOSCompatible
            _TraitChanges.updateAll(fallback: nil)
            press(false)
            settle()
            #expect(ripple.subviews.isEmpty && ripple.alpha == 0)
            UITheme.current = .material
            _TraitChanges.updateAll(fallback: nil)
            button.layoutIfNeeded()

            // It goes away while it's pressed.
            let last = try #require(button._stateLayer?._ripple)
            press(true)
            #expect(last.circle != nil)
            button.removeFromSuperview()
            #expect(last.circle == nil && !last.isPressed && last.alpha == 0 && last.layer.animationKeys() == nil)
        }
    }

    @Test(arguments: [false, true]) func reusedRowsHaveNoRipple(configured: Bool) throws {
        try withWindow { window, root in
            let cell = UITableViewCell(style: .default, reuseIdentifier: nil)
            if configured { cell.backgroundConfiguration = .listPlainCell() }
            cell.frame = CGRect(x: 0, y: 100, width: 400, height: 56)
            root.view.addSubview(cell)
            window.layoutIfNeeded()
            @MainActor func ripples(_ view: UIView) -> [_Ripple] { view.subviews.flatMap { ($0 as? _Ripple).map { [$0] } ?? ripples($0) } }
            cell.isHighlighted = true
            #expect(ripples(cell).count == 1)
            cell.isHighlighted = false
            #expect(ripples(cell).count == 1)
            // It's recycled, and back as another row before the ripple would have faded.
            cell.removeFromSuperview()
            #expect(ripples(cell).isEmpty)
            root.view.addSubview(cell)
            #expect(ripples(cell).isEmpty)
            // And it shows the next press, which ends in a theme without ripples too.
            cell.isHighlighted = true
            #expect(ripples(cell).count == 1)
            UITheme.current = .iOSCompatible
            _TraitChanges.updateAll(fallback: nil)
            cell.isHighlighted = false
            settle()
            #expect(ripples(cell).isEmpty)
        }
    }

    // MARK: Navigation

    /// What the app hears, in order.
    private final class Calls: NSObject, UINavigationControllerDelegate {
        var all: [String] = []
        func navigationController(_ navigationController: UINavigationController, willShow viewController: UIViewController, animated: Bool) { all.append("willShow \(viewController.title ?? "")") }
        func navigationController(_ navigationController: UINavigationController, didShow viewController: UIViewController, animated: Bool) { all.append("didShow \(viewController.title ?? "")") }
    }

    private final class Screen: UIViewController {
        let calls: Calls
        init(_ title: String, _ calls: Calls) { self.calls = calls; super.init(nibName: nil, bundle: nil); self.title = title }
        required init?(coder: NSCoder) { fatalError() }
        override func viewWillAppear(_ animated: Bool) { super.viewWillAppear(animated); calls.all.append("willAppear \(title!)") }
        override func viewDidAppear(_ animated: Bool) { super.viewDidAppear(animated); calls.all.append("didAppear \(title!)") }
        override func viewWillDisappear(_ animated: Bool) { super.viewWillDisappear(animated); calls.all.append("willDisappear \(title!)") }
        override func viewDidDisappear(_ animated: Bool) { super.viewDidDisappear(animated); calls.all.append("didDisappear \(title!)") }
    }

    @Test func callbacksComeInTheSameOrderInEveryTheme() {
        func calls(_ theme: UITheme) -> [String] {
            let calls = Calls()
            withWindow(theme) { window, _ in
                let nav = UINavigationController(rootViewController: Screen("a", calls))
                nav.delegate = calls
                window.rootViewController = nav
                window.layoutIfNeeded()
                @MainActor func log(_ name: String) { nav.transitionCoordinator?.animate(alongsideTransition: { _ in calls.all.append("along \(name)") }, completion: { _ in calls.all.append("end \(name)") }) }
                // A push that's interrupted by a pop, two pops in a row, and a dismissal while presenting.
                nav.pushViewController(Screen("b", calls), animated: true)
                log("push")
                frame(at: CACurrentMediaTime() + 0.1)
                nav.popViewController(animated: true)
                settle()
                #expect(nav.viewControllers.count == 1 && !nav._transitioning)
                nav.setViewControllers([nav.viewControllers[0], Screen("c", calls), Screen("d", calls)], animated: false)
                window.layoutIfNeeded()
                nav.popViewController(animated: true)
                nav.popViewController(animated: true)
                settle()
                #expect(nav.viewControllers.count == 1 && !nav._transitioning && nav.view.subviews.filter { $0 === nav.topViewController?.view }.count == 1)
                #expect(nav.topViewController?.view.transform == .identity && nav.topViewController?.view.alpha == 1)
                for style in [UIModalPresentationStyle.pageSheet, .popover] {
                    let sheet = Screen("s", calls)
                    sheet.modalPresentationStyle = style
                    nav.present(sheet, animated: true) { calls.all.append("presented") }
                    log("present")
                    frame(at: CACurrentMediaTime() + 0.05)
                    nav.dismiss(animated: true) { calls.all.append("dismissed") }
                    settle()
                    #expect(nav.presentedViewController == nil && sheet.view.window == nil)
                }
                let alert = UIAlertController(title: "Title", message: nil, preferredStyle: .alert)
                nav.present(alert, animated: true) { calls.all.append("alert") }
                settle()
                nav.dismiss(animated: true) { calls.all.append("alert gone") }
                settle()
                #expect(nav.presentedViewController == nil)
            }
            return calls.all
        }
        let reference = calls(.iOS)
        #expect(reference.count > 30 && reference.contains("dismissed") && reference.contains("end present"))
        #expect(calls(.material) == reference)
        withoutMotion { #expect(calls(.iOS) == calls(.material)) }
    }

    private func navigation(in window: UIWindow, rtl: Bool = false) -> (UINavigationController, UIViewController, UIViewController) {
        let root = UIViewController(), next = UIViewController(), nav = UINavigationController(rootViewController: root)
        for v in [root, next, nav] as [UIViewController] {
            v.view.backgroundColor = .white
            if rtl { v.view.semanticContentAttribute = .forceRightToLeft }
        }
        window.rootViewController = nav
        window.layoutIfNeeded()
        return (nav, root, next)
    }

    @Test(arguments: [false, true]) func pushAndPopShift(rtl: Bool) throws {
        try withWindow { window, _ in
            let (nav, root, next) = navigation(in: window, rtl: rtl), side: CGFloat = rtl ? -1 : 1
            var start = CACurrentMediaTime()
            nav.pushViewController(next, animated: true)
            // The push starts clear and shifted. Read where its animations start: the presentation now
            // depends on how long a busy runner took since the push.
            let layer = next.view.layer
            let moves = (layer.animationKeys() ?? []).compactMap { layer.animation(forKey: $0) as? CABasicAnimation }
            let fade = try #require(moves.first { $0.keyPath == "opacity" })
            let shifts = moves.filter { $0.keyPath == "transform" }
            #expect(fade.fromValue as? Float ?? 1 < 0.01 && !shifts.isEmpty)
            #expect(abs(shifts.reduce(0) { $0 + (($1.fromValue as? CATransform3D)?.m41 ?? 0) } - 96 * side) < 2)
            #expect(root.view.transform.tx == -96 * side && next.view.transform == .identity)
            frame(at: start + 0.2)
            #expect(next.view.layer.presentation()?.opacity == 1 && nav._transitioning)
            frame(at: start + 0.6)
            #expect(root.view.superview == nil && root.view.transform == .identity && !nav._transitioning)

            // Android's back, which reaches the navigation controller as a call.
            start = CACurrentMediaTime()
            #expect(_AppHost._handleBack(root: nav))
            #expect(next.view.transform.tx == 96 * side && next.view.alpha == 0)
            frame(at: start + 0.6)
            #expect(nav.viewControllers == [root] && next.view.superview == nil && next.view.alpha == 1 && root.view.transform == .identity)
        }
    }

    @Test func navigationDoesNotMoveWithoutMotion() throws {
        withoutMotion {
            withWindow { window, _ in
                let (nav, root, next) = navigation(in: window)
                nav.pushViewController(next, animated: true)
                #expect(!nav._transitioning && root.view.superview == nil && next.view.alpha == 1 && next.view.transform == .identity)
            }
        }
    }

    @Test(arguments: [false, true]) func edgeSwipeFollowsTheFinger(rtl: Bool) throws {
        try withWindow { window, _ in
            let (nav, root, next) = navigation(in: window, rtl: rtl)
            nav.pushViewController(next, animated: false)
            window.layoutIfNeeded()
            func x(_ x: CGFloat) -> CGFloat { rtl ? 400 - x : x }
            let driver = ScrollTouchDriver(window: window), side: CGFloat = rtl ? -1 : 1
            var id = driver.drag(from: CGPoint(x: x(30), y: 400), to: CGPoint(x: x(130), y: 400), duration: 1, lift: false)
            #expect(abs(next.view.transform.tx * side - 100) < 12 && root.view.superview != nil)
            driver.time += 1
            driver.send(id, .ended, CGPoint(x: x(130), y: 400))
            frame(at: CACurrentMediaTime() + 1)
            #expect(nav.viewControllers == [root, next] && next.view.transform == .identity)

            id = driver.drag(from: CGPoint(x: x(30), y: 400), to: CGPoint(x: x(330), y: 400), duration: 1)
            frame(at: CACurrentMediaTime() + 1)
            #expect(nav.viewControllers == [root] && next.view.superview == nil && root.view.transform == .identity)
            // The system's back for the same swipe does nothing more, when it comes late; the next one does.
            #expect(_InteractivePopGestureRecognizer.takesBack(in: window) && !_InteractivePopGestureRecognizer.takesBack(in: window))
            nav.pushViewController(next, animated: false)
            driver.drag(from: CGPoint(x: x(30), y: 400), to: CGPoint(x: x(330), y: 400), duration: 1)
            driver.send(ScrollTouchDriver.newID(), .began, CGPoint(x: 200, y: 400))
            #expect(nav.viewControllers == [root] && !_InteractivePopGestureRecognizer.takesBack(in: window))
        }
    }

    // MARK: Presentation

    @Test func dialogRisesAndFades() throws {
        try withWindow { window, root in
            let alert = UIAlertController(title: "Title", message: nil, preferredStyle: .alert)
            alert.addAction(UIAlertAction(title: "OK", style: .default))
            let start = CACurrentMediaTime()
            var shown = false
            root.present(alert, animated: true) { shown = true }
            let view = try #require(alert._alertView), first = try #require(view.layer.presentation())
            #expect(abs(first.affineTransform().ty - 20) < 2 && first.affineTransform().a == 1 && first.opacity < 0.1)
            frame(at: start + 0.4)
            #expect(shown && view.alpha == 1)
            alert.dismiss(animated: true)
            #expect(view.transform.ty == -10 && view.alpha == 0)
            frame(at: CACurrentMediaTime() + 0.4)
            #expect(root.presentedViewController == nil)
        }
    }

    @Test func popoverGrowsFromItsSource() throws {
        try withWindow { window, root in
            let content = UIViewController()
            content.modalPresentationStyle = .popover
            content.preferredContentSize = CGSize(width: 200, height: 200)
            content.popoverPresentationController?.sourceView = root.view
            content.popoverPresentationController?.sourceRect = CGRect(x: 180, y: 100, width: 40, height: 40)
            content.popoverPresentationController?.permittedArrowDirections = .up
            content.popoverPresentationController?.delegate = NoAdaptation.shared
            root.present(content, animated: true)
            let popover = try #require(content.popoverPresentationController?.presentedView), first = try #require(popover.layer.presentation())
            #expect(abs(first.affineTransform().a - 0.8) < 0.02 && first.opacity < 0.1)
            #expect(abs(first.frame.minY - popover.frame.minY) < 1) // the side at the source stays
            frame(at: CACurrentMediaTime() + 1)
            content.dismiss(animated: true)
            #expect(abs(popover.transform.a - 0.8) < 1e-6)
            frame(at: CACurrentMediaTime() + 1)
            #expect(root.presentedViewController == nil)
        }
    }
    final class NoAdaptation: NSObject, UIPopoverPresentationControllerDelegate {
        static let shared = NoAdaptation()
        func adaptivePresentationStyle(for controller: UIPresentationController, traitCollection: UITraitCollection) -> UIModalPresentationStyle { .none }
    }

    @Test func sheetsFadeWithoutMotion() throws {
        try withoutMotion {
            try withWindow { _, root in
                let sheet = UIViewController()
                sheet.modalPresentationStyle = .pageSheet
                root.present(sheet, animated: true)
                let view = try #require(sheet.sheetPresentationController?.presentedView)
                #expect((view.layer.presentation()?.opacity ?? 1) < 0.1 && view.layer.presentation()?.frame.minY == view.frame.minY)
                frame(at: CACurrentMediaTime() + 1)
                #expect(view.alpha == 1)
            }
        }
    }

    // MARK: Scrolling

    private final class Log: NSObject, UIScrollViewDelegate {
        var offsets: [CGFloat] = []
        var ends = 0
        func scrollViewDidScroll(_ scrollView: UIScrollView) { offsets.append(scrollView.contentOffset.y) }
        func scrollViewDidEndDecelerating(_ scrollView: UIScrollView) { ends += 1 }
    }

    private func scrollView(in window: UIWindow) -> (UIScrollView, ScrollTouchDriver, Log) {
        let scroll = UIScrollView(frame: window.bounds), log = Log()
        scroll.contentSize = CGSize(width: 400, height: 4000)
        window.addSubview(scroll)
        window.layoutIfNeeded()
        scroll.delegate = log
        return (scroll, ScrollTouchDriver(window: window), log)
    }

    /// Runs frames until the stretch is gone.
    private func release(_ scroll: UIScrollView, _ driver: ScrollTouchDriver) -> [CGFloat] {
        var seen: [CGFloat] = []
        while scroll._stretch != .zero || scroll._isMoving, seen.count < 600 {
            driver.time += 1.0 / 60
            scroll._advance(to: driver.time)
            seen.append(scroll._stretch.y)
        }
        return seen
    }

    @Test func pullingPastTheTopStretches() throws {
        try withWindow { window, _ in
            let (scroll, driver, log) = scrollView(in: window), delegate = log
            let top = UIButton(frame: CGRect(x: 0, y: 0, width: 400, height: 100)), low = UIButton(frame: CGRect(x: 0, y: 700, width: 400, height: 100))
            scroll.addSubview(top)
            scroll.addSubview(low)
            let id = driver.drag(from: CGPoint(x: 200, y: 200), to: CGPoint(x: 200, y: 610), duration: 1, lift: false)
            #expect(scroll.contentOffset == .zero && delegate.offsets.allSatisfy { $0 == 0 })
            #expect(scroll._stretch.y < -0.48 && scroll._stretch.y > -0.52 && scroll._stretch.x == 0)
            // The content is larger from the top edge down, and touches and frames agree.
            let shown = low.convert(low.bounds, to: window)
            #expect(top.convert(CGPoint.zero, to: window).y == 0 && shown.minY > 710 && shown.minY < 722)
            #expect(scroll.hitTest(CGPoint(x: 200, y: shown.minY + 1), with: nil) === low && scroll.hitTest(CGPoint(x: 200, y: 701), with: nil) === scroll)
            // Back the same way: the stretch goes first, then the content scrolls.
            driver.time += 0.1
            driver.send(id, .moved, CGPoint(x: 200, y: 300))
            #expect(scroll._stretch.y > -0.13 && scroll.contentOffset.y == 0)
            driver.send(id, .moved, CGPoint(x: 200, y: 100))
            #expect(scroll._stretch.y == 0 && scroll.contentOffset.y > 80 && CATransform3DIsIdentity(scroll.layer.sublayerTransform))
            driver.send(id, .cancelled, CGPoint(x: 200, y: 100))
        }
    }

    @Test func stretchSpringsBack() {
        withWindow { window, _ in
            let (scroll, driver, _) = scrollView(in: window)
            driver.drag(from: CGPoint(x: 200, y: 200), to: CGPoint(x: 200, y: 610), duration: 1, pause: 0.3)
            let seen = release(scroll, driver)
            #expect(seen.count > 5 && seen.count < 40 && seen.allSatisfy { $0 <= 0 } && zip(seen, seen.dropFirst()).allSatisfy { $0 <= $1 })
            #expect(scroll._stretch == .zero && scroll.contentOffset == .zero)
        }
    }

    @Test func settingTheOffsetDuringAStretchStays() {
        withWindow { window, _ in
            let (scroll, driver, _) = scrollView(in: window)
            driver.drag(from: CGPoint(x: 200, y: 200), to: CGPoint(x: 200, y: 610), duration: 1, pause: 0.3)
            #expect(scroll._stretch.y < -0.3)
            scroll.setContentOffset(CGPoint(x: 0, y: 1000), animated: false)
            // A drag right after starts from there, not from as far as the stretch was.
            driver.drag(from: CGPoint(x: 200, y: 400), to: CGPoint(x: 200, y: 350), duration: 1, lift: false)
            #expect(scroll.contentOffset.y > 1030 && scroll.contentOffset.y < 1060 && scroll._stretch == .zero)
        }
    }

    @Test func onlyTheAxisThatScrollsStretches() {
        withWindow { window, _ in
            let (outer, driver, _) = scrollView(in: window)
            let inner = UIScrollView(frame: CGRect(x: 0, y: 100, width: 400, height: 200))
            inner.contentSize = CGSize(width: 1200, height: 200)
            inner.contentInset.left = 20
            outer.addSubview(inner)
            window.layoutIfNeeded()
            inner.contentOffset.x = -20
            driver.drag(from: CGPoint(x: 100, y: 200), to: CGPoint(x: 300, y: 200), duration: 1, lift: false)
            #expect(inner._stretch.x < -0.4 && inner._stretch.y == 0 && outer._stretch == .zero && inner.contentOffset.x == -20)
        }
    }

    @Test func flingStretchesTheEndItReaches() {
        withWindow { window, _ in
            let (scroll, driver, log) = scrollView(in: window)
            scroll.contentOffset.y = 2900
            driver.drag(from: CGPoint(x: 200, y: 600), to: CGPoint(x: 200, y: 300), duration: 0.1)
            #expect(scroll.isDecelerating)
            let seen = release(scroll, driver)
            #expect((seen.max() ?? 0) > 0.05 && seen.allSatisfy { $0 >= 0 } && scroll.contentOffset.y == 3200)
            #expect(log.offsets.allSatisfy { $0 <= 3200 } && log.ends == 1)
        }
    }

    @Test func nothingStretchesWithoutBouncesOrMotion() {
        withWindow { window, _ in
            let (scroll, driver, _) = scrollView(in: window)
            scroll.bounces = false
            driver.drag(from: CGPoint(x: 200, y: 200), to: CGPoint(x: 200, y: 600), duration: 1, lift: false)
            #expect(scroll._stretch == .zero && scroll.contentOffset == .zero)
        }
        withoutMotion {
            withWindow { window, _ in
                let (scroll, driver, _) = scrollView(in: window)
                driver.drag(from: CGPoint(x: 200, y: 200), to: CGPoint(x: 200, y: 600), duration: 1, lift: false)
                #expect(scroll._stretch == .zero && scroll.contentOffset == .zero)
            }
        }
    }

    @Test func refreshControlAndPagingStillWork() {
        withWindow { window, _ in
            let (scroll, driver, _) = scrollView(in: window)
            let refresh = UIRefreshControl()
            scroll.refreshControl = refresh
            window.layoutIfNeeded()
            driver.drag(from: CGPoint(x: 200, y: 100), to: CGPoint(x: 200, y: 700), duration: 1)
            #expect(refresh.isRefreshing && scroll._stretch == .zero)
        }
        withWindow { window, _ in
            let (scroll, driver, _) = scrollView(in: window)
            scroll.isPagingEnabled = true
            driver.drag(from: CGPoint(x: 200, y: 600), to: CGPoint(x: 200, y: 400), duration: 0.1)
            _ = release(scroll, driver)
            #expect(scroll.contentOffset.y == 800)
        }
        // A fast swipe past the last page stretches it, and the offset stays.
        withWindow { window, _ in
            let (scroll, driver, log) = scrollView(in: window)
            scroll.isPagingEnabled = true
            let end = scroll.contentSize.height - scroll.bounds.height
            scroll.contentOffset.y = end
            driver.drag(from: CGPoint(x: 200, y: 600), to: CGPoint(x: 200, y: 400), duration: 0.1)
            let seen = release(scroll, driver)
            #expect((seen.max() ?? 0) > 0.05 && scroll._stretch == .zero && scroll.contentOffset.y == end && log.offsets.allSatisfy { $0 <= end } && log.ends == 1)
        }
    }

    @Test func flingFollowsAndroidsSpline() {
        // OverScroller's numbers for 5000 dp/s: 3178 dp in 1.8 seconds.
        var fling = _SplineFling(velocity: 5000)
        #expect(abs(fling.distance - 3170) < 60 && abs(fling.duration - 1.81) < 0.03)
        var x: CGFloat = 0, steps: [CGFloat] = []
        while !fling.isDone { let d = fling.advance(1.0 / 60); x += d; steps.append(d) }
        #expect(abs(x - fling.distance) < 0.01 && steps[0] > steps[40] && steps[40] > steps[90])
        #expect(_SplineFling(velocity: -5000).distance == -fling.distance)

        func target(_ configure: (UIScrollView) -> Void) -> CGFloat {
            var y: CGFloat = 0
            withWindow { window, _ in
                let (scroll, driver, _) = scrollView(in: window)
                configure(scroll)
                driver.drag(from: CGPoint(x: 200, y: 600), to: CGPoint(x: 200, y: 400), duration: 0.2)
                _ = release(scroll, driver)
                y = scroll.contentOffset.y
            }
            return y
        }
        let spline = target { _ in }
        #expect(spline > 300 && spline < 500)
        // The app's rate wins, also when it's iOS's normal one.
        #expect(abs(target { $0.decelerationRate = .fast } - spline) > 50 && target { $0.decelerationRate = .normal } != spline)
    }
}
}

private extension CAMediaTimingFunction {
    var _isLinearForTests: Bool { abs(evaluate(0.25) - 0.25) < 1e-6 && abs(evaluate(0.8) - 0.8) < 1e-6 }
}
