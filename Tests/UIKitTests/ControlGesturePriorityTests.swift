import Testing
import UIKitPlatform
@testable import UIKit

extension SharedStateTests {
/// As on iOS, a button's tap wins over a single-tap recognizer on one of its ancestors.
@MainActor @Suite struct ControlGesturePriorityTests {
    func setUp() -> (container: UIView, button: UIButton, driver: ScrollTouchDriver, taps: () -> Int, presses: () -> Int) {
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 800))
        window.isHidden = false
        let container = UIView(frame: window.bounds)
        window.addSubview(container)
        let button = UIButton(type: .system)
        button.frame = CGRect(x: 100, y: 100, width: 100, height: 44)
        container.addSubview(button)
        var taps = 0, presses = 0
        container.addGestureRecognizer(UITapGestureRecognizer { _ in taps += 1 })
        button.addAction(UIAction { _ in presses += 1 }, for: .touchUpInside)
        return (container, button, ScrollTouchDriver(window: window), { taps }, { presses })
    }

    @Test func buttonWinsOverAnAncestorsSingleTap() {
        let (_, _, d, taps, presses) = setUp()
        d.tap(CGPoint(x: 150, y: 120))
        #expect(presses() == 1)
        #expect(taps() == 0)
        // Outside the button the ancestor's recognizer still works.
        d.time += 1
        d.tap(CGPoint(x: 300, y: 500))
        #expect(taps() == 1)
        #expect(presses() == 1)
    }

    @Test func disabledButtonsLeaveTheTapToTheAncestor() {
        let (_, button, d, taps, presses) = setUp()
        button.isEnabled = false
        d.tap(CGPoint(x: 150, y: 120))
        #expect(taps() == 1)
        #expect(presses() == 0)
    }

    @Test func otherGesturesOnAncestorsStillRecognize() {
        let (container, _, d, _, presses) = setUp()
        var doubles = 0
        let double = UITapGestureRecognizer { _ in doubles += 1 }
        double.numberOfTapsRequired = 2
        container.addGestureRecognizer(double)
        d.tap(CGPoint(x: 150, y: 120))
        d.time += 0.1
        d.tap(CGPoint(x: 150, y: 120))
        #expect(doubles == 1)
        #expect(presses() == 1)
    }

    @Test func recognizersOnTheButtonItselfStillRecognize() {
        let (_, button, d, taps, _) = setUp()
        var own = 0
        button.addGestureRecognizer(UITapGestureRecognizer { _ in own += 1 })
        d.tap(CGPoint(x: 150, y: 120))
        #expect(own == 1)
        #expect(taps() == 0)
    }

    @Test func plainControlsDoNotBlockAncestors() {
        let (container, _, d, taps, _) = setUp()
        let control = UIControl(frame: CGRect(x: 0, y: 300, width: 100, height: 100))
        container.addSubview(control)
        d.tap(CGPoint(x: 50, y: 350))
        #expect(taps() == 1)
    }
}
}
