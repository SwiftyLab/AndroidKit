import Foundation
import CoreGraphics
import QuartzCore
import UIKitFoundationShims
import FoundationNetworking
import CoreImage
import CoreData
import CoreLocation
import CoreText
import LinkPresentation
import UniformTypeIdentifiers
import UserNotifications
import Symbols
import DeveloperToolsSupport

/// A quick flick in one of `direction`'s directions with `numberOfTouchesRequired` fingers. It's discrete:
/// it recognizes (`.ended`) as soon as the fingers have moved far and fast enough along the direction, and
/// fails if they stray sideways, go the other way or take too long, as on iOS.
@preconcurrency @MainActor open class UISwipeGestureRecognizer: UIGestureRecognizer {
    open var direction: UISwipeGestureRecognizer.Direction = .right
    open var numberOfTouchesRequired = 1

    /// How far the fingers must travel along the direction, in points.
    static let minimumDistance: CGFloat = 50
    /// How long the swipe may take to cover that distance.
    static let maximumDuration: TimeInterval = 0.5
    /// How far the fingers may drift across the direction, in points, and as a fraction of the travel along it.
    static let maximumDrift: CGFloat = 40
    static let maximumDriftRatio: CGFloat = 0.6

    private var start = CGPoint.zero
    private var startTime: TimeInterval = 0
    private var maxTouches = 0

    private var liveTouches: [UITouch] { _touches.filter { $0.phase != .ended && $0.phase != .cancelled } }

    open override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
        _lastTouches = _touches
        guard state == .possible else { return }
        let count = liveTouches.count
        if count > numberOfTouchesRequired { state = .failed; return }
        // Measure from when the last finger came down.
        maxTouches = max(maxTouches, count)
        start = location(in: nil)
        startTime = event.timestamp
    }

    open override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent) {
        guard state == .possible else { return }
        guard liveTouches.count == numberOfTouchesRequired else { return }
        let p = location(in: nil)
        let dx = p.x - start.x, dy = p.y - start.y
        if event.timestamp - startTime > Self.maximumDuration { state = .failed; return }
        var best: (along: CGFloat, across: CGFloat)?
        for (d, along, across) in [(Direction.right, dx, dy), (.left, -dx, dy), (.down, dy, dx), (.up, -dy, dx)] where direction.contains(d) {
            if best == nil || along > best!.along { best = (along, abs(across)) }
        }
        guard let best else { state = .failed; return }
        // Too far sideways, or clearly heading elsewhere.
        if best.across > Self.maximumDrift || (hypot(dx, dy) > 20 && best.across > max(best.along, 0) * Self.maximumDriftRatio) {
            state = .failed
            return
        }
        if best.along >= Self.minimumDistance { state = .ended }
    }

    open override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) {
        _lastTouches = _touches
        if state == .possible, liveTouches.isEmpty { state = .failed }
    }

    open override func reset() {
        maxTouches = 0
    }

    // MARK: @generated stubs begin UISwipeGestureRecognizer
    // MARK: @generated stubs end
}
