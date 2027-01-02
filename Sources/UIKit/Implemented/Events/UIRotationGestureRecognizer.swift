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

/// Two fingers turning. `rotation` is the angle (radians, clockwise positive) the line between them has
/// turned since the gesture began, and `velocity` its rate in radians per second. It begins once they've
/// turned a few degrees, so a pinch alone doesn't rotate; with a delegate that allows it, it recognizes
/// alongside a `UIPinchGestureRecognizer` on the same fingers.
@preconcurrency @MainActor open class UIRotationGestureRecognizer: UIGestureRecognizer {
    /// How far the fingers must turn before the gesture begins, in radians (about 4°).
    static let hysteresis: CGFloat = 0.07

    /// The fingers' angle at a rotation of 0.
    private var baseAngle: CGFloat = 0
    /// The last angle measured, kept continuous across ±π.
    private var lastAngle: CGFloat = 0
    private var _rotation: CGFloat = 0
    private var _velocity: CGFloat = 0
    private var lastSample: (time: TimeInterval, rotation: CGFloat)?

    open var rotation: CGFloat {
        get { _rotation }
        set {
            baseAngle = lastAngle - newValue
            _rotation = newValue
            lastSample = nil
            _velocity = 0
        }
    }

    open var velocity: CGFloat { _velocity }

    private var liveTouches: [UITouch] { _touches.filter { $0.phase != .ended && $0.phase != .cancelled } }

    private var currentAngle: CGFloat? {
        let live = liveTouches
        guard live.count >= 2 else { return nil }
        let a = live[0]._location, b = live[1]._location
        var angle = atan2(b.y - a.y, b.x - a.x)
        // Unwrap so turning past ±π keeps counting.
        while angle - lastAngle > .pi { angle -= 2 * .pi }
        while angle - lastAngle < -.pi { angle += 2 * .pi }
        return angle
    }

    open override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
        _lastTouches = _touches
        guard liveTouches.count >= 2 else { return }
        let live = liveTouches
        let a = live[0]._location, b = live[1]._location
        let angle = atan2(b.y - a.y, b.x - a.x)
        if state == .possible {
            lastAngle = angle
            baseAngle = angle
            _rotation = 0
            lastSample = (event.timestamp, 0)
        } else {
            // Another pair of fingers: keep the rotation continuous.
            lastAngle = angle
            rotation = _rotation
        }
    }

    open override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent) {
        guard let angle = currentAngle else { return }
        lastAngle = angle
        let r = angle - baseAngle
        if state == .possible {
            guard abs(r) > Self.hysteresis else { return }
            // Start from where the fingers are, without the hysteresis' jump.
            _rotation = r
            sample(event.timestamp)
            state = .began
        } else if state == .began || state == .changed {
            _rotation = r
            sample(event.timestamp)
            state = .changed
        }
    }

    open override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) {
        _lastTouches = _touches
        if liveTouches.count >= 2 {
            // A third finger lifted: measure from the two still down.
            let live = liveTouches
            lastAngle = atan2(live[1]._location.y - live[0]._location.y, live[1]._location.x - live[0]._location.x)
            rotation = _rotation
            return
        }
        if state == .began || state == .changed {
            state = .ended
        } else if state == .possible, liveTouches.isEmpty {
            state = .failed
        }
    }

    private func sample(_ time: TimeInterval) {
        if let last = lastSample, time > last.time {
            let v = (_rotation - last.rotation) / CGFloat(time - last.time)
            _velocity = _velocity == 0 ? v : _velocity * 0.4 + v * 0.6
        }
        lastSample = (time, _rotation)
    }

    open override func reset() {
        _rotation = 0
        _velocity = 0
        baseAngle = 0
        lastAngle = 0
        lastSample = nil
    }

    // MARK: @generated stubs begin UIRotationGestureRecognizer
    // MARK: @generated stubs end
}
