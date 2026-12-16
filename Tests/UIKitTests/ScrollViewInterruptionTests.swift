import Testing
import UIKitPlatform
@testable import UIKit

extension SharedStateTests {
/// Touches that interrupt a scroll view's motion, the real 150 ms content-touch delay, nested scroll
/// views, and content views vetoing an ancestor's recognizer.
@MainActor @Suite struct ScrollViewInterruptionTests {
    func make() -> (UIWindow, UIScrollView, ScrollTouchDriver) {
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 800))
        window.isHidden = false
        let sv = UIScrollView(frame: window.bounds)
        sv.contentSize = CGSize(width: 400, height: 4000)
        window.addSubview(sv)
        window.layoutIfNeeded()
        return (window, sv, ScrollTouchDriver(window: window))
    }

    final class TouchView: UIView {
        var began = 0
        var veto = false
        override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) { began += 1 }
        override func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
            !(veto && gestureRecognizer is UIPanGestureRecognizer)
        }
    }

    @Test func touchStopsAnAnimatedScroll() {
        let (_, sv, d) = make()
        let button = TouchView(frame: CGRect(x: 0, y: 0, width: 400, height: 4000))
        sv.addSubview(button)
        sv.setContentOffset(CGPoint(x: 0, y: 1000), animated: true)
        d.time += 0.1
        sv._advance(to: d.time)
        let id = ScrollTouchDriver.newID()
        d.send(id, .began, CGPoint(x: 100, y: 100))
        #expect(!sv.isScrollAnimating)
        let stopped = sv.contentOffset.y
        #expect(stopped > 0 && stopped < 1000)
        d.time += 0.1
        sv._advance(to: d.time)
        #expect(sv.contentOffset.y == stopped)
        // The touch only stopped the scroll: the content doesn't get it.
        d.send(id, .ended, CGPoint(x: 100, y: 100))
        #expect(button.began == 0)
    }

    @Test func heldTouchReachesContentWhenTheDelayTimerFires() async throws {
        let (_, sv, d) = make()
        let content = TouchView(frame: CGRect(x: 0, y: 0, width: 400, height: 400))
        sv.addSubview(content)
        let id = ScrollTouchDriver.newID()
        d.send(id, .began, CGPoint(x: 100, y: 100))
        #expect(content.began == 0)
        try await Task.sleep(for: .milliseconds(400))
        #expect(content.began == 1)
        d.send(id, .ended, CGPoint(x: 100, y: 100))
    }

    @Test func innerScrollViewOnTheSameAxisWins() {
        let (window, outer, d) = make()
        let inner = UIScrollView(frame: CGRect(x: 0, y: 100, width: 400, height: 300))
        inner.contentSize = CGSize(width: 400, height: 2000)
        outer.addSubview(inner)
        window.layoutIfNeeded()
        d.drag(from: CGPoint(x: 200, y: 350), to: CGPoint(x: 200, y: 200), steps: 10, duration: 0.3, pause: 0.2)
        #expect(outer.contentOffset.y == 0)
        #expect(inner.contentOffset.y > 100)
    }

    @Test func contentViewCanVetoTheScrollViewsPan() {
        let (_, sv, d) = make()
        let content = TouchView(frame: CGRect(x: 0, y: 0, width: 400, height: 400))
        content.veto = true
        sv.addSubview(content)
        d.drag(from: CGPoint(x: 200, y: 350), to: CGPoint(x: 200, y: 150), steps: 10, duration: 0.3, pause: 0.2)
        #expect(sv.contentOffset.y == 0)
        content.veto = false
        d.drag(from: CGPoint(x: 200, y: 350), to: CGPoint(x: 200, y: 150), steps: 10, duration: 0.3, pause: 0.2)
        #expect(sv.contentOffset.y > 100)
    }
}
}
