import Testing
import UIKitPlatform
@testable import UIKit

extension SharedStateTests {
/// The gesture recognizer behavior scroll views rely on: pan translation and velocity, failure
/// requirements, simultaneous recognition, touch cancellation and pinch.
@MainActor @Suite struct ScrollViewGestureTests {
    final class TouchView: UIView {
        var events: [String] = []
        override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) { events.append("began") }
        override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) { if events.last != "moved" { events.append("moved") } }
        override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) { events.append("ended") }
        override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) { events.append("cancelled") }
    }

    final class Simultaneous: NSObject, UIGestureRecognizerDelegate {
        func gestureRecognizer(_ g: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool { true }
    }

    func setUp() -> (UIWindow, TouchView, ScrollTouchDriver) {
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 800))
        window.isHidden = false
        let view = TouchView(frame: window.bounds)
        window.addSubview(view)
        return (window, view, ScrollTouchDriver(window: window))
    }

    @Test func panTranslationAndVelocity() {
        let (_, view, d) = setUp()
        var states: [UIGestureRecognizer.State] = []
        let pan = UIPanGestureRecognizer { states.append($0.state) }
        view.addGestureRecognizer(pan)
        let p = pan
        let id = ScrollTouchDriver.newID()
        d.send(id, .began, CGPoint(x: 100, y: 100))
        // 5 points per 5 ms: 1000 points per second.
        for i in 1...20 {
            d.time += 0.005
            d.send(id, .moved, CGPoint(x: 100, y: 100 + CGFloat(i) * 5))
        }
        #expect(states.first == .began)
        #expect(p.translation(in: view) == CGPoint(x: 0, y: 100))
        #expect(abs(p.velocity(in: view).y - 1000) < 1)
        // Resting before the lift leaves no velocity.
        d.time += 0.2
        d.send(id, .ended, CGPoint(x: 100, y: 200))
        #expect(states.last == .ended)
        #expect(p.velocity(in: view) == .zero)
    }

    @Test func panTranslationStaysContinuousWhenFingersComeAndGo() {
        let (_, view, d) = setUp()
        let pan = UIPanGestureRecognizer(target: nil, action: nil)
        view.addGestureRecognizer(pan)
        let a = ScrollTouchDriver.newID(), b = ScrollTouchDriver.newID()
        d.send(a, .began, CGPoint(x: 100, y: 100))
        d.time += 0.01
        d.send(a, .moved, CGPoint(x: 100, y: 150))
        #expect(pan.translation(in: nil) == CGPoint(x: 0, y: 50))
        // A second finger far away doesn't move the centroid's translation.
        d.time += 0.01
        d.send([(a, .stationary, CGPoint(x: 100, y: 150)), (b, .began, CGPoint(x: 300, y: 500))])
        #expect(pan.translation(in: nil) == CGPoint(x: 0, y: 50))
        d.time += 0.01
        d.send([(a, .moved, CGPoint(x: 100, y: 160)), (b, .moved, CGPoint(x: 300, y: 510))])
        #expect(pan.translation(in: nil) == CGPoint(x: 0, y: 60))
        // Lifting one doesn't either.
        d.time += 0.01
        d.send([(a, .stationary, CGPoint(x: 100, y: 160)), (b, .ended, CGPoint(x: 300, y: 510))])
        #expect(pan.translation(in: nil) == CGPoint(x: 0, y: 60))
        d.time += 0.01
        d.send(a, .moved, CGPoint(x: 100, y: 170))
        #expect(pan.translation(in: nil) == CGPoint(x: 0, y: 70))
        d.send(a, .ended, CGPoint(x: 100, y: 170))
        #expect(pan.state == .possible)
    }

    @Test func setTranslationRebases() {
        let (_, view, d) = setUp()
        let pan = UIPanGestureRecognizer(target: nil, action: nil)
        view.addGestureRecognizer(pan)
        let id = d.drag(from: CGPoint(x: 100, y: 100), to: CGPoint(x: 100, y: 200), lift: false)
        pan.setTranslation(.zero, in: view)
        d.time += 0.01
        d.send(id, .moved, CGPoint(x: 100, y: 230))
        #expect(pan.translation(in: view) == CGPoint(x: 0, y: 30))
        d.send(id, .ended, CGPoint(x: 100, y: 230))
    }

    @Test func recognizedPanCancelsTheViewsTouches() {
        let (_, view, d) = setUp()
        view.addGestureRecognizer(UIPanGestureRecognizer(target: nil, action: nil))
        d.drag(from: CGPoint(x: 100, y: 100), to: CGPoint(x: 100, y: 200))
        #expect(view.events == ["began", "moved", "cancelled"])
        // Unless it doesn't cancel touches.
        view.events = []
        view.gestureRecognizers?.first?.cancelsTouchesInView = false
        d.drag(from: CGPoint(x: 100, y: 100), to: CGPoint(x: 100, y: 200))
        #expect(view.events == ["began", "moved", "ended"])
    }

    @Test func continuousRecognizerWaitingForFailureBeginsNotEnds() {
        let (_, view, d) = setUp()
        var states: [UIGestureRecognizer.State] = []
        let pan = UIPanGestureRecognizer { states.append($0.state) }
        let tap = UITapGestureRecognizer(target: nil, action: nil)
        view.addGestureRecognizer(pan)
        view.addGestureRecognizer(tap)
        pan.require(toFail: tap)
        let id = ScrollTouchDriver.newID()
        d.send(id, .began, CGPoint(x: 100, y: 100))
        // The pan passes its threshold first, then the tap fails on the same move: the pan begins.
        d.time += 0.01
        d.send(id, .moved, CGPoint(x: 100, y: 130))
        #expect(states == [.began])
        d.time += 0.01
        d.send(id, .moved, CGPoint(x: 100, y: 140))
        #expect(states == [.began, .changed])
        d.send(id, .ended, CGPoint(x: 100, y: 140))
        #expect(states.last == .ended)
    }

    @Test func requirementOnAnotherViewDoesNotBlock() {
        let (window, view, d) = setUp()
        let other = UIView(frame: CGRect(x: 0, y: 0, width: 10, height: 10))
        window.addSubview(other)
        let tapElsewhere = UITapGestureRecognizer(target: nil, action: nil)
        other.addGestureRecognizer(tapElsewhere)
        var fired = 0
        let tap = UITapGestureRecognizer { _ in fired += 1 }
        view.addGestureRecognizer(tap)
        tap.require(toFail: tapElsewhere)
        d.tap(CGPoint(x: 200, y: 400))
        #expect(fired == 1)
    }

    @Test func singleTapWaitsForDoubleTapToFail() {
        let (_, view, d) = setUp()
        var single = 0, double = 0
        let singleTap = UITapGestureRecognizer { _ in single += 1 }
        let doubleTap = UITapGestureRecognizer { _ in double += 1 }
        doubleTap.numberOfTapsRequired = 2
        view.addGestureRecognizer(singleTap)
        view.addGestureRecognizer(doubleTap)
        singleTap.require(toFail: doubleTap)
        d.tap(CGPoint(x: 200, y: 400))
        #expect(single == 0)
        d.time += 0.1
        d.tap(CGPoint(x: 200, y: 400))
        #expect(double == 1)
        #expect(single == 0)
    }

    @Test func delegateCanLetRecognizersWorkTogether() {
        let (_, view, d) = setUp()
        var a = 0, b = 0
        let first = UIPanGestureRecognizer { _ in a += 1 }
        let second = UIPanGestureRecognizer { _ in b += 1 }
        view.addGestureRecognizer(first)
        view.addGestureRecognizer(second)
        d.drag(from: CGPoint(x: 100, y: 100), to: CGPoint(x: 100, y: 200))
        #expect(a > 0 && b == 0)
        a = 0
        let simultaneous = Simultaneous()
        second.delegate = simultaneous
        d.drag(from: CGPoint(x: 100, y: 100), to: CGPoint(x: 100, y: 200))
        #expect(a > 0 && b > 0)
    }

    @Test func pinchScaleAndVelocity() {
        let (_, view, d) = setUp()
        var states: [UIGestureRecognizer.State] = []
        let pinch = UIPinchGestureRecognizer { states.append($0.state) }
        view.addGestureRecognizer(pinch)
        let a = ScrollTouchDriver.newID(), b = ScrollTouchDriver.newID()
        d.send(a, .began, CGPoint(x: 150, y: 300))
        // One finger alone never pinches.
        d.time += 0.01
        d.send(a, .moved, CGPoint(x: 140, y: 300))
        #expect(states.isEmpty)
        d.send([(a, .stationary, CGPoint(x: 140, y: 300)), (b, .began, CGPoint(x: 240, y: 300))])
        for i in 1...10 {
            d.time += 0.01
            d.send([(a, .moved, CGPoint(x: 140 - CGFloat(i) * 5, y: 300)), (b, .moved, CGPoint(x: 240 + CGFloat(i) * 5, y: 300))])
        }
        #expect(states.first == .began)
        #expect(abs(pinch.scale - 2) < 0.001)
        // 0.1 scale per 10 ms.
        #expect(abs(pinch.velocity - 10) < 0.5)
        #expect(abs(pinch.location(in: view).x - 190) < 0.001)
        d.send([(a, .ended, CGPoint(x: 90, y: 300)), (b, .ended, CGPoint(x: 290, y: 300))])
        #expect(states.last == .ended)
        #expect(pinch.scale == 1)
    }
}
}
