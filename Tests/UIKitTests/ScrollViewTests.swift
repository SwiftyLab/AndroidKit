import Testing
import UIKitPlatform
@testable import UIKit

/// Drives touches through the real touch router with synthetic timestamps (pixel scale 1, so window
/// points are pixels), and the scroll view's physics with synthetic frame times.
@MainActor final class ScrollTouchDriver {
    let window: UIWindow
    var time: TimeInterval = 1000
    private static var nextID = 1000

    init(window: UIWindow) { self.window = window }

    static func newID() -> Int { nextID += 1; return nextID }

    func send(_ touches: [(id: Int, phase: TouchPhase, point: CGPoint)]) {
        let pointers = touches.map { PlatformTouch(id: $0.id, phase: $0.phase, x: Float($0.point.x), y: Float($0.point.y), timestamp: time) }
        _TouchRouter.shared.handle(pointers, windows: [window], scale: 1) { window.sendEvent($0) }
    }

    func send(_ id: Int, _ phase: TouchPhase, _ p: CGPoint) { send([(id, phase, p)]) }

    /// Down at `from`, moves to `to` in `steps` equal steps over `duration`, and (if `lift`) up at `to`
    /// after `pause` more seconds.
    @discardableResult
    func drag(from: CGPoint, to: CGPoint, steps: Int = 10, duration: TimeInterval = 0.2, pause: TimeInterval = 0, lift: Bool = true) -> Int {
        let id = Self.newID()
        send(id, .began, from)
        for i in 1...steps {
            time += duration / Double(steps)
            let f = CGFloat(i) / CGFloat(steps)
            send(id, .moved, CGPoint(x: from.x + (to.x - from.x) * f, y: from.y + (to.y - from.y) * f))
        }
        time += pause
        if lift { send(id, .ended, to) }
        return id
    }

    func tap(_ p: CGPoint) {
        let id = Self.newID()
        send(id, .began, p)
        time += 0.08
        send(id, .ended, p)
    }

    /// Runs frames at `fps` until the scroll view comes to rest (or `limit` seconds pass); returns the
    /// offsets seen.
    @discardableResult
    func runFrames(_ scrollView: UIScrollView, fps: Double = 60, limit: TimeInterval = 10) -> [CGPoint] {
        var seen: [CGPoint] = []
        let end = time + limit
        while time < end {
            time += 1 / fps
            scrollView._advance(to: time)
            seen.append(scrollView.contentOffset)
            if !scrollView._isMoving { break }
        }
        return seen
    }

    /// Runs frames for `seconds`, whatever moves.
    func run(_ scrollView: UIScrollView, for seconds: TimeInterval, fps: Double = 60) {
        let end = time + seconds
        while time < end {
            time += 1 / fps
            scrollView._advance(to: time)
        }
    }
}

/// Records delegate calls in order.
@MainActor final class ScrollRecorder: NSObject, UIScrollViewDelegate {
    var calls: [String] = []
    var lastVelocity = CGPoint.zero
    var proposedTarget = CGPoint.zero
    var overrideTarget: CGPoint?
    var zoomView: UIView?

    func scrollViewDidScroll(_ scrollView: UIScrollView) { if calls.last != "didScroll" { calls.append("didScroll") } }
    func scrollViewWillBeginDragging(_ scrollView: UIScrollView) { calls.append("willBeginDragging") }
    func scrollViewWillEndDragging(_ scrollView: UIScrollView, withVelocity velocity: CGPoint, targetContentOffset: UnsafeMutablePointer<CGPoint>) {
        calls.append("willEndDragging")
        lastVelocity = velocity
        proposedTarget = targetContentOffset.pointee
        if let t = overrideTarget { targetContentOffset.pointee = t }
    }
    func scrollViewDidEndDragging(_ scrollView: UIScrollView, willDecelerate decelerate: Bool) { calls.append("didEndDragging(\(decelerate))") }
    func scrollViewWillBeginDecelerating(_ scrollView: UIScrollView) { calls.append("willBeginDecelerating") }
    func scrollViewDidEndDecelerating(_ scrollView: UIScrollView) { calls.append("didEndDecelerating") }
    func scrollViewDidEndScrollingAnimation(_ scrollView: UIScrollView) { calls.append("didEndScrollingAnimation") }
    func viewForZooming(in scrollView: UIScrollView) -> UIView? { zoomView }
    func scrollViewWillBeginZooming(_ scrollView: UIScrollView, with view: UIView?) { calls.append("willBeginZooming") }
    func scrollViewDidZoom(_ scrollView: UIScrollView) { if calls.last != "didZoom" { calls.append("didZoom") } }
    func scrollViewDidEndZooming(_ scrollView: UIScrollView, with view: UIView?, atScale scale: CGFloat) { calls.append("didEndZooming(\(scale))") }
}

@MainActor private func makeScrollView(size: CGSize = CGSize(width: 400, height: 800), content: CGSize = CGSize(width: 400, height: 4000))
    -> (UIWindow, UIScrollView, ScrollTouchDriver) {
    let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 500, height: 900))
    window.isHidden = false
    let scrollView = UIScrollView(frame: CGRect(origin: .zero, size: size))
    scrollView.contentSize = content
    window.addSubview(scrollView)
    window.layoutIfNeeded()
    return (window, scrollView, ScrollTouchDriver(window: window))
}

private func near(_ a: CGFloat, _ b: CGFloat, _ tolerance: CGFloat = 0.5) -> Bool { abs(a - b) <= tolerance }

extension SharedStateTests {
@MainActor @Suite struct ScrollViewTests {
    @Test func contentOffsetIsBoundsOrigin() {
        let (_, sv, _) = makeScrollView()
        sv.contentOffset = CGPoint(x: 0, y: 120)
        #expect(sv.bounds.origin == CGPoint(x: 0, y: 120))
        var b = sv.bounds
        b.origin.y = 300
        sv.bounds = b
        #expect(sv.contentOffset.y == 300)
        // Subviews move with the bounds origin: a point of content converts accordingly.
        let child = UIView(frame: CGRect(x: 0, y: 400, width: 10, height: 10))
        sv.addSubview(child)
        #expect(child.convert(CGPoint.zero, to: sv.superview) == CGPoint(x: 0, y: 100))
    }

    @Test func dragMovesContentOffset() {
        let (_, sv, d) = makeScrollView()
        let recorder = ScrollRecorder()
        sv.delegate = recorder
        let id = d.drag(from: CGPoint(x: 200, y: 600), to: CGPoint(x: 200, y: 300), steps: 30, duration: 0.6, lift: false)
        #expect(sv.isTracking)
        #expect(sv.isDragging)
        // The pan begins after 10 points (at the 20-point step); content follows the finger, less those 10.
        #expect(near(sv.contentOffset.y, 290))
        #expect(sv.contentOffset.x == 0)
        // Rest, then lift: no velocity, so no deceleration.
        d.time += 0.2
        d.send(id, .ended, CGPoint(x: 200, y: 300))
        #expect(!sv.isDragging)
        #expect(!sv.isTracking)
        #expect(!sv.isDecelerating)
        #expect(near(sv.contentOffset.y, 290))
        #expect(recorder.calls == ["willBeginDragging", "didScroll", "willEndDragging", "didEndDragging(false)"])
    }

    @Test func rubberBandsPastTheTopAndSpringsBack() {
        let (_, sv, d) = makeScrollView()
        let id = d.drag(from: CGPoint(x: 200, y: 100), to: CGPoint(x: 200, y: 300), steps: 20, duration: 0.4, pause: 0.2, lift: false)
        // 190 points past the edge (200 minus the 10 it takes to recognize), banded over the 800-point height.
        let expected = -(1 - 1 / (190 * 0.55 / 800 + 1)) * 800
        #expect(near(sv.contentOffset.y, expected, 0.1))
        #expect(sv.contentOffset.y > -190)
        d.send(id, .ended, CGPoint(x: 200, y: 300))
        #expect(sv.isDecelerating)
        let frames = d.runFrames(sv)
        #expect(!sv.isDecelerating)
        #expect(sv.contentOffset.y == 0)
        // The spring doesn't overshoot into the content.
        #expect(frames.allSatisfy { $0.y <= 0.001 })
    }

    @Test func flingDeceleratesAndStopsWithinBounds() {
        let (_, sv, d) = makeScrollView()
        let recorder = ScrollRecorder()
        sv.delegate = recorder
        sv.contentOffset = CGPoint(x: 0, y: 500)
        // 200 points up in 50 ms: 4000 points per second.
        d.drag(from: CGPoint(x: 200, y: 600), to: CGPoint(x: 200, y: 400), steps: 10, duration: 0.05)
        #expect(near(recorder.lastVelocity.y, 4, 0.2))
        #expect(sv.isDecelerating)
        let releaseOffset = sv.contentOffset.y
        // iOS's projection: v / (1000 · ln(1 / 0.998)) ≈ v · 0.4995 s.
        let projected = releaseOffset + recorder.lastVelocity.y * 1000 / (-1000 * log(0.998))
        #expect(near(recorder.proposedTarget.y, projected, 1))
        let frames = d.runFrames(sv)
        #expect(!sv.isDecelerating)
        #expect(near(sv.contentOffset.y, projected, 4))
        #expect(frames.allSatisfy { $0.y >= 0 && $0.y <= 3200 })
        // Offsets only ever increase while decelerating.
        #expect(zip(frames, frames.dropFirst()).allSatisfy { $0.y <= $1.y + 0.001 })
        #expect(recorder.calls.last == "didEndDecelerating")
    }

    @Test func flingPastTheEndBouncesBack() {
        let (_, sv, d) = makeScrollView(content: CGSize(width: 400, height: 1200))
        sv.contentOffset = CGPoint(x: 0, y: 300)
        d.drag(from: CGPoint(x: 200, y: 600), to: CGPoint(x: 200, y: 400), steps: 10, duration: 0.05)
        let frames = d.runFrames(sv)
        let maxOffset = sv._maxOffset.y
        #expect(maxOffset == 400)
        #expect((frames.map(\.y).max() ?? 0) > maxOffset + 5)
        #expect(sv.contentOffset.y == maxOffset)
    }

    @Test func physicsDoesNotDependOnFrameRate() {
        func run(_ fps: Double) -> [CGFloat] {
            var motion = _AxisMotion(mode: .decelerate, velocity: 3000)
            var x: CGFloat = 0
            var positions: [CGFloat] = []
            let k = 1000 * log(CGFloat(0.998))
            let steps = Int(fps * 2)
            for i in 1...steps {
                motion.step(&x, dt: CGFloat(1 / fps), range: 0...1000, bounces: true, exponent: k)
                if i % Int(fps / 4) == 0 { positions.append(x) }
            }
            return positions
        }
        let slow = run(20), fast = run(240)
        #expect(slow.count == fast.count)
        for (a, b) in zip(slow, fast) { #expect(near(a, b, 0.5)) }
        // It went past 1000, bounced, and is settling back at the edge.
        #expect(near(fast.last!, 1000, 1))
    }

    @Test func pagingSnapsToPages() {
        let (_, sv, d) = makeScrollView(size: CGSize(width: 300, height: 200), content: CGSize(width: 1200, height: 200))
        sv.isPagingEnabled = true
        // A slow drag less than half a page goes back.
        d.drag(from: CGPoint(x: 250, y: 100), to: CGPoint(x: 150, y: 100), steps: 10, duration: 0.5, pause: 0.2)
        d.runFrames(sv)
        #expect(sv.contentOffset.x == 0)
        // More than half a page goes on.
        d.drag(from: CGPoint(x: 280, y: 100), to: CGPoint(x: 80, y: 100), steps: 10, duration: 0.5, pause: 0.2)
        d.runFrames(sv)
        #expect(sv.contentOffset.x == 300)
        // A quick flick of 40 points turns the page.
        d.drag(from: CGPoint(x: 200, y: 100), to: CGPoint(x: 150, y: 100), steps: 5, duration: 0.03)
        let frames = d.runFrames(sv)
        #expect(sv.contentOffset.x == 600)
        // Never past the page it's settling on.
        #expect(frames.allSatisfy { $0.x <= 600.001 })
        // A hard fling still moves just one page.
        d.drag(from: CGPoint(x: 290, y: 100), to: CGPoint(x: 10, y: 100), steps: 5, duration: 0.03)
        d.runFrames(sv)
        #expect(sv.contentOffset.x == 900)
    }

    /// A busy main thread gets a drag's moves together: the one that begins the drag is already far along.
    @Test func aDragThatArrivesAsOneMoveFollowsTheFinger() {
        let (_, sv, d) = makeScrollView(size: CGSize(width: 300, height: 200), content: CGSize(width: 1200, height: 200))
        sv.isPagingEnabled = true
        let id = d.drag(from: CGPoint(x: 280, y: 100), to: CGPoint(x: 80, y: 100), steps: 1, duration: 0.3, lift: false)
        // Less the 10 points it takes to begin.
        #expect(near(sv.contentOffset.x, 190))
        d.time += 0.2
        d.send(id, .ended, CGPoint(x: 80, y: 100))
        d.runFrames(sv)
        #expect(sv.contentOffset.x == 300)
    }

    @Test func delegateCallOrderForAFling() {
        let (_, sv, d) = makeScrollView()
        let recorder = ScrollRecorder()
        sv.delegate = recorder
        sv.contentOffset = CGPoint(x: 0, y: 1000)
        recorder.calls = []
        d.drag(from: CGPoint(x: 200, y: 600), to: CGPoint(x: 200, y: 450), steps: 6, duration: 0.06)
        d.runFrames(sv)
        #expect(recorder.calls == ["willBeginDragging", "didScroll", "willEndDragging", "didEndDragging(true)",
                                   "willBeginDecelerating", "didScroll", "didEndDecelerating"])
    }

    @Test func willEndDraggingTargetIsHonored() {
        let (_, sv, d) = makeScrollView()
        let recorder = ScrollRecorder()
        recorder.overrideTarget = CGPoint(x: 0, y: 1000)
        sv.delegate = recorder
        sv.contentOffset = CGPoint(x: 0, y: 500)
        d.drag(from: CGPoint(x: 200, y: 600), to: CGPoint(x: 200, y: 450), steps: 6, duration: 0.06)
        let frames = d.runFrames(sv)
        #expect(sv.contentOffset.y == 1000)
        #expect(frames.allSatisfy { $0.y <= 1000.001 })
        // A target behind the motion is reached too.
        recorder.overrideTarget = CGPoint(x: 0, y: 200)
        d.drag(from: CGPoint(x: 200, y: 600), to: CGPoint(x: 200, y: 450), steps: 6, duration: 0.06)
        d.runFrames(sv)
        #expect(sv.contentOffset.y == 200)
    }

    @Test func animatedSetContentOffset() {
        let (_, sv, d) = makeScrollView()
        let recorder = ScrollRecorder()
        sv.delegate = recorder
        sv.setContentOffset(CGPoint(x: 0, y: 500), animated: true)
        #expect(sv.isScrollAnimating)
        #expect(sv.contentOffset.y == 0)
        d.time += 1 / 60
        sv._advance(to: d.time)
        d.time += 0.1
        sv._advance(to: d.time)
        #expect(sv.contentOffset.y > 0 && sv.contentOffset.y < 500)
        d.runFrames(sv)
        #expect(sv.contentOffset.y == 500)
        #expect(!sv.isScrollAnimating)
        #expect(recorder.calls == ["didScroll", "didEndScrollingAnimation"])
        // Not animated: immediate, no animation callback.
        recorder.calls = []
        sv.setContentOffset(CGPoint(x: 0, y: 100), animated: false)
        #expect(sv.contentOffset.y == 100)
        #expect(recorder.calls == ["didScroll"])
    }

    @Test func touchStopsDeceleration() {
        let (_, sv, d) = makeScrollView()
        sv.contentOffset = CGPoint(x: 0, y: 500)
        d.drag(from: CGPoint(x: 200, y: 600), to: CGPoint(x: 200, y: 400), steps: 10, duration: 0.05)
        d.time += 0.1
        sv._advance(to: d.time)
        d.time += 0.1
        sv._advance(to: d.time)
        #expect(sv.isDecelerating)
        let id = ScrollTouchDriver.newID()
        d.send(id, .began, CGPoint(x: 100, y: 100))
        #expect(!sv.isDecelerating)
        #expect(sv.isTracking)
        let stopped = sv.contentOffset.y
        d.time += 0.1
        sv._advance(to: d.time)
        #expect(sv.contentOffset.y == stopped)
        d.send(id, .ended, CGPoint(x: 100, y: 100))
        #expect(!sv.isTracking)
    }

    @Test func scrollRectToVisible() {
        let (_, sv, _) = makeScrollView()
        sv.scrollRectToVisible(CGRect(x: 0, y: 2000, width: 50, height: 100), animated: false)
        #expect(sv.contentOffset.y == 1300)
        sv.scrollRectToVisible(CGRect(x: 0, y: 1500, width: 50, height: 100), animated: false)
        #expect(sv.contentOffset.y == 1300)
        sv.scrollRectToVisible(CGRect(x: 0, y: 100, width: 50, height: 100), animated: false)
        #expect(sv.contentOffset.y == 100)
        sv.scrollRectToVisible(CGRect(x: 0, y: 3990, width: 50, height: 100), animated: false)
        #expect(sv.contentOffset.y == 3200)
    }

    @Test func directionalLock() {
        let (_, sv, d) = makeScrollView(content: CGSize(width: 2000, height: 4000))
        sv.isDirectionalLockEnabled = true
        sv.contentOffset = CGPoint(x: 500, y: 500)
        d.drag(from: CGPoint(x: 200, y: 600), to: CGPoint(x: 180, y: 300), steps: 30, duration: 0.6, pause: 0.2)
        #expect(sv.contentOffset.x == 500)
        #expect(sv.contentOffset.y > 700)
    }

    @Test func notScrollableAxisLeavesTheDragToOthers() {
        // A horizontal strip inside a vertical scroll view: vertical drags scroll the outer one.
        let (window, outer, d) = makeScrollView()
        let strip = UIScrollView(frame: CGRect(x: 0, y: 200, width: 400, height: 200))
        strip.contentSize = CGSize(width: 1600, height: 200)
        outer.addSubview(strip)
        window.layoutIfNeeded()
        d.drag(from: CGPoint(x: 200, y: 350), to: CGPoint(x: 200, y: 250), steps: 10, duration: 0.3, pause: 0.2)
        #expect(strip.contentOffset == .zero)
        #expect(near(outer.contentOffset.y, 90))
        outer.contentOffset = .zero
        d.drag(from: CGPoint(x: 300, y: 300), to: CGPoint(x: 100, y: 300), steps: 10, duration: 0.3, pause: 0.2)
        #expect(outer.contentOffset == .zero)
        #expect(near(strip.contentOffset.x, 190))
    }

    @Test func flashShowsIndicatorsThatFade() {
        let (_, sv, d) = makeScrollView()
        sv.flashScrollIndicators()
        let indicators = sv.subviews.compactMap { $0 as? _UIScrollViewScrollIndicator }.filter { !$0.isHidden }
        #expect(indicators.count == 1)
        let bar = indicators[0]
        #expect(bar.alpha == 1)
        #expect(bar.frame.width == 3)
        #expect(near(bar.frame.maxX, 397))
        // Sized to the visible fraction: 800 of 4000 points of a 794-point track.
        #expect(near(bar.frame.height, 794 * 0.2, 0.5))
        d.run(sv, for: 0.5)
        #expect(bar.alpha == 1)
        d.run(sv, for: 1)
        #expect(bar.alpha == 0)
    }
}
}

extension SharedStateTests {
@MainActor @Suite struct ScrollViewInsetTests {
    @Test func adjustedContentInsetFollowsTheSafeArea() {
        let screen = UIScreen.main
        let saved = screen._display
        defer { screen._update(saved) }
        // A 400×800-point screen at scale 2, with a 24-point status bar and a 48-point gesture bar.
        screen._update(DisplayInfo(width: 800, height: 1600, scale: 2, safeArea: SIMD4(48, 0, 96, 0)))
        let window = UIWindow(frame: screen.bounds)
        window.isHidden = false
        let sv = UIScrollView(frame: window.bounds)
        sv.contentSize = CGSize(width: 400, height: 3000)
        window.addSubview(sv)
        sv.layoutIfNeeded()
        #expect(sv.safeAreaInsets == UIEdgeInsets(top: 24, left: 0, bottom: 48, right: 0))
        #expect(sv.adjustedContentInset == UIEdgeInsets(top: 24, left: 0, bottom: 48, right: 0))
        // Content starts below the status bar.
        #expect(sv.contentOffset.y == -24)
        #expect(sv._maxOffset.y == 2248) // 3000 + 48 - 800

        sv.contentInset = UIEdgeInsets(top: 10, left: 0, bottom: 0, right: 0)
        #expect(sv.adjustedContentInset.top == 34)

        sv.contentInsetAdjustmentBehavior = .never
        #expect(sv.adjustedContentInset == UIEdgeInsets(top: 10, left: 0, bottom: 0, right: 0))

        // Content that fits doesn't scroll, so .scrollableAxes leaves the insets alone...
        sv.contentInset = .zero
        sv.contentSize = CGSize(width: 400, height: 300)
        sv.contentInsetAdjustmentBehavior = .scrollableAxes
        #expect(sv.adjustedContentInset == .zero)
        // ...unless it bounces anyway; and .always always adds them.
        sv.alwaysBounceVertical = true
        #expect(sv.adjustedContentInset.top == 24)
        sv.alwaysBounceVertical = false
        sv.contentInsetAdjustmentBehavior = .always
        #expect(sv.adjustedContentInset == UIEdgeInsets(top: 24, left: 0, bottom: 48, right: 0))
    }
}
}

extension SharedStateTests {
@MainActor @Suite struct ScrollViewContentTouchTests {
    final class Button: UIButton {
        var events: [String] = []
        override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) { events.append("began"); super.touchesBegan(touches, with: event) }
        override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) { events.append("cancelled"); super.touchesCancelled(touches, with: event) }
        override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) { events.append("ended"); super.touchesEnded(touches, with: event) }
    }

    final class CancellingScrollView: UIScrollView {
        override func touchesShouldCancel(in view: UIView) -> Bool { true }
    }

    @MainActor func setUp(_ given: UIScrollView? = nil) -> (UIScrollView, Button, ScrollTouchDriver, () -> Int) {
        let scrollView = given ?? UIScrollView(frame: CGRect(x: 0, y: 0, width: 400, height: 800))
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 800))
        window.isHidden = false
        scrollView.contentSize = CGSize(width: 400, height: 3000)
        window.addSubview(scrollView)
        let button = Button(frame: CGRect(x: 100, y: 300, width: 200, height: 100))
        var taps = 0
        button.addAction(UIAction { _ in taps += 1 }, for: .touchUpInside)
        scrollView.addSubview(button)
        window.layoutIfNeeded()
        return (scrollView, button, ScrollTouchDriver(window: window), { taps })
    }

    @Test func tapReachesAButtonInside() {
        let (sv, button, d, taps) = setUp()
        d.tap(CGPoint(x: 200, y: 350))
        #expect(taps() == 1)
        #expect(button.events == ["began", "ended"])
        #expect(sv.contentOffset == .zero)
    }

    @Test func quickDragFromAButtonScrollsAndNeverTouchesIt() {
        let (sv, button, d, taps) = setUp()
        d.drag(from: CGPoint(x: 200, y: 380), to: CGPoint(x: 200, y: 200), steps: 6, duration: 0.06)
        #expect(taps() == 0)
        #expect(button.events.isEmpty)
        #expect(sv.contentOffset.y > 100)
    }

    @Test func heldTouchReachesTheButtonAfterTheDelay() {
        let (sv, button, d, _) = setUp()
        let id = ScrollTouchDriver.newID()
        d.send(id, .began, CGPoint(x: 200, y: 350))
        #expect(button.events.isEmpty)
        #expect(button.isHighlighted == false)
        // The 150 ms timer: the delay fails and the router hands the touch on.
        sv._delayRecognizer.state = .failed
        _TouchRouter.shared.releaseDelayedTouches()
        #expect(button.events == ["began"])
        #expect(button.isHighlighted)
        // A control keeps the touch: dragging from it doesn't scroll (touchesShouldCancel is false).
        d.time += 0.1
        d.send(id, .moved, CGPoint(x: 200, y: 250))
        #expect(sv.contentOffset == .zero)
        #expect(!sv.isDragging)
        d.send(id, .ended, CGPoint(x: 200, y: 250))
        #expect(button.events == ["began", "ended"])
    }

    @Test func dragCancelsTheButtonWhenTouchesShouldCancel() {
        let (sv, button, d, taps) = setUp(CancellingScrollView(frame: CGRect(x: 0, y: 0, width: 400, height: 800)))
        sv.delaysContentTouches = false
        d.drag(from: CGPoint(x: 200, y: 380), to: CGPoint(x: 200, y: 200), steps: 10, duration: 0.3)
        #expect(button.events == ["began", "cancelled"])
        #expect(taps() == 0)
        #expect(!button.isHighlighted)
        #expect(sv.contentOffset.y > 100)
    }

    @Test func withoutDelayAButtonGetsTheTouchAtOnce() {
        let (sv, button, d, taps) = setUp()
        sv.delaysContentTouches = false
        let id = ScrollTouchDriver.newID()
        d.send(id, .began, CGPoint(x: 200, y: 350))
        #expect(button.events == ["began"])
        d.send(id, .ended, CGPoint(x: 200, y: 350))
        #expect(taps() == 1)
    }

    @Test func canCancelContentTouchesOffKeepsPlainViewsTracking() {
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 800))
        window.isHidden = false
        let sv = UIScrollView(frame: window.bounds)
        sv.contentSize = CGSize(width: 400, height: 3000)
        sv.delaysContentTouches = false
        window.addSubview(sv)
        let plain = UIView(frame: CGRect(x: 0, y: 0, width: 400, height: 600))
        sv.addSubview(plain)
        let d = ScrollTouchDriver(window: window)
        // By default a plain view gives the touch up to the drag.
        d.drag(from: CGPoint(x: 200, y: 380), to: CGPoint(x: 200, y: 200), steps: 10, duration: 0.3, pause: 0.2)
        #expect(sv.contentOffset.y > 100)
        sv.contentOffset = .zero
        sv.canCancelContentTouches = false
        d.drag(from: CGPoint(x: 200, y: 380), to: CGPoint(x: 200, y: 200), steps: 10, duration: 0.3, pause: 0.2)
        #expect(sv.contentOffset == .zero)
    }
}
}

extension SharedStateTests {
@MainActor @Suite struct ScrollViewZoomTests {
    @Test func pinchZoomsAroundTheFingers() {
        let (window, sv, d) = makeScrollView(content: CGSize(width: 400, height: 400))
        let image = UIView(frame: CGRect(x: 0, y: 0, width: 400, height: 400))
        sv.addSubview(image)
        let recorder = ScrollRecorder()
        recorder.zoomView = image
        sv.delegate = recorder
        sv.minimumZoomScale = 1
        sv.maximumZoomScale = 4
        #expect(sv.pinchGestureRecognizer != nil)
        window.layoutIfNeeded()

        // Two fingers around (200, 200), 100 points apart, spreading to 200 points.
        let a = ScrollTouchDriver.newID(), b = ScrollTouchDriver.newID()
        d.send([(a, .began, CGPoint(x: 150, y: 200)), (b, .began, CGPoint(x: 250, y: 200))])
        for i in 1...10 {
            d.time += 0.02
            let half = 50 + CGFloat(i) * 5
            d.send([(a, .moved, CGPoint(x: 200 - half, y: 200)), (b, .moved, CGPoint(x: 200 + half, y: 200))])
        }
        #expect(sv.isZooming)
        #expect(near(sv.zoomScale, 2, 0.01))
        #expect(near(sv.contentSize.width, 800, 1))
        #expect(near(image.frame.minX, 0, 0.001) && near(image.frame.minY, 0, 0.001))
        // The content point under the fingers (200, 200) stays there: now at 400 in content, so offset 200.
        #expect(near(sv.contentOffset.x, 200, 1))
        #expect(near(sv.contentOffset.y, 200, 1))
        d.send([(a, .ended, CGPoint(x: 100, y: 200)), (b, .ended, CGPoint(x: 300, y: 200))])
        #expect(!sv.isZooming)
        #expect(recorder.calls.first == "willBeginZooming")
        #expect(recorder.calls.contains("didEndZooming(2.0)"))
    }

    @Test func zoomScaleClampsAndBouncesBack() {
        let (_, sv, d) = makeScrollView(content: CGSize(width: 400, height: 400))
        let image = UIView(frame: CGRect(x: 0, y: 0, width: 400, height: 400))
        sv.addSubview(image)
        let recorder = ScrollRecorder()
        recorder.zoomView = image
        sv.delegate = recorder
        sv.minimumZoomScale = 0.5
        sv.maximumZoomScale = 2
        sv.zoomScale = 3
        #expect(sv.zoomScale == 2)
        sv.setZoomScale(1, animated: true)
        d.runFrames(sv)
        #expect(sv.zoomScale == 1)
        // Pinching past the maximum rubber-bands, then springs back on release.
        let a = ScrollTouchDriver.newID(), b = ScrollTouchDriver.newID()
        d.send([(a, .began, CGPoint(x: 150, y: 200)), (b, .began, CGPoint(x: 250, y: 200))])
        for i in 1...10 {
            d.time += 0.02
            let half = 50 + CGFloat(i) * 15
            d.send([(a, .moved, CGPoint(x: 200 - half, y: 200)), (b, .moved, CGPoint(x: 200 + half, y: 200))])
        }
        #expect(sv.zoomScale > 2 && sv.zoomScale < 4)
        d.send([(a, .ended, CGPoint(x: 0, y: 200)), (b, .ended, CGPoint(x: 400, y: 200))])
        #expect(sv.isZoomBouncing)
        d.runFrames(sv)
        #expect(near(sv.zoomScale, 2, 0.0001))
        #expect(sv.contentOffset.x >= sv._minOffset.x - 0.01 && sv.contentOffset.x <= sv._maxOffset.x + 0.01)
    }

    @Test func zoomToRect() {
        let (_, sv, _) = makeScrollView(content: CGSize(width: 400, height: 800))
        let image = UIView(frame: CGRect(x: 0, y: 0, width: 400, height: 800))
        sv.addSubview(image)
        let recorder = ScrollRecorder()
        recorder.zoomView = image
        sv.delegate = recorder
        sv.maximumZoomScale = 4
        sv.zoom(to: CGRect(x: 100, y: 200, width: 200, height: 400), animated: false)
        #expect(sv.zoomScale == 2)
        #expect(sv.contentOffset == CGPoint(x: 200, y: 400))
    }
}
}
