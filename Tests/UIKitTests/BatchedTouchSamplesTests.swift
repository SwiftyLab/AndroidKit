import Testing
import UIKitPlatform
@testable import UIKit

/// Android batches a frame's moves into one event, the earlier positions as its history.
@MainActor private final class MoveRecorder: UIView {
    var coalesced: [[CGPoint]] = []
    var times: [[TimeInterval]] = []
    var endsWithTheTouch: [Bool] = []

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = touches.first, let samples = event?.coalescedTouches(for: touch) else { return }
        coalesced.append(samples.map { $0.location(in: self) })
        times.append(samples.map(\.timestamp))
        endsWithTheTouch.append(samples.last === touch)
    }
}

@MainActor private final class DragEndRecorder: NSObject, UIScrollViewDelegate {
    var velocity: CGPoint?
    func scrollViewWillEndDragging(_ scrollView: UIScrollView, withVelocity velocity: CGPoint,
                                   targetContentOffset: UnsafeMutablePointer<CGPoint>) {
        self.velocity = velocity
    }
}

@MainActor private func window(with view: UIView) -> UIWindow {
    let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 400))
    window.isHidden = false
    view.frame = window.bounds
    window.addSubview(view)
    window.layoutIfNeeded()
    return window
}

@MainActor private func send(_ window: UIWindow, _ id: Int, _ phase: TouchPhase, x: Float, at time: Double,
                             history: [PlatformTouchSample] = []) {
    var touch = PlatformTouch(id: id, phase: phase, x: x, y: 200, timestamp: time)
    touch.history = history
    _TouchRouter.shared.handle([touch], windows: [window], scale: 1) { window.sendEvent($0) }
}

extension SharedStateTests {
@MainActor @Suite struct BatchedTouchSamplesTests {
    @Test func coalescedTouchesGiveTheBatchedPositionsInOrder() {
        let view = MoveRecorder()
        let window = window(with: view)
        send(window, 7001, .began, x: 100, at: 50)
        send(window, 7001, .moved, x: 130, at: 50.03,
             history: [PlatformTouchSample(x: 110, y: 200, timestamp: 50.01), PlatformTouchSample(x: 120, y: 200, timestamp: 50.02)])
        send(window, 7001, .moved, x: 140, at: 50.04)
        send(window, 7001, .ended, x: 140, at: 50.05)
        #expect(view.coalesced == [[CGPoint(x: 110, y: 200), CGPoint(x: 120, y: 200), CGPoint(x: 130, y: 200)],
                                   [CGPoint(x: 140, y: 200)]])
        #expect(view.times == [[50.01, 50.02, 50.03], [50.04]])
        #expect(view.endsWithTheTouch == [true, true])
    }

    /// A move whose earlier positions came batched: without them the finger seems to have rested before lifting.
    @Test func aDragsVelocityCountsTheBatchedPositions() throws {
        let scrollView = UIScrollView()
        let window = window(with: scrollView)
        scrollView.contentSize = CGSize(width: 2000, height: 400)
        let recorder = DragEndRecorder()
        scrollView.delegate = recorder
        send(window, 7002, .began, x: 300, at: 80)
        send(window, 7002, .moved, x: 200, at: 80.3, history: (1...5).map { i in
            PlatformTouchSample(x: 300 - Float(i) * 16, y: 200, timestamp: 80.2 + Double(i) * 0.016)
        })
        send(window, 7002, .ended, x: 200, at: 80.3)
        let velocity = try #require(recorder.velocity)
        // The finger went left about a point a millisecond: the content moves right as fast.
        #expect(velocity.x > 0.5)
        #expect(velocity.y == 0)
    }
}
}
