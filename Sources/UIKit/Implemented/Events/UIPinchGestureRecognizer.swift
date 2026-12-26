import Foundation
import FoundationNetworking
import CoreGraphics
import QuartzCore
import UIKitFoundationShims
import CoreImage
import CoreData
import CoreLocation
import CoreText
import LinkPresentation
import UniformTypeIdentifiers
import UserNotifications
import Symbols
import DeveloperToolsSupport

/// A two-finger pinch. `scale` is the distance between the fingers relative to where the pinch started;
/// it begins once that distance has changed by a few points.
@preconcurrency @MainActor open class UIPinchGestureRecognizer: UIGestureRecognizer {
    /// The distance between the two fingers that corresponds to a scale of 1.
    private var baseDistance: CGFloat = 0
    private var _scale: CGFloat = 1
    private var _velocity: CGFloat = 0
    private var lastSample: (time: TimeInterval, scale: CGFloat)?
    /// How much the fingers' distance must change before the pinch begins, in points.
    private static let hysteresis: CGFloat = 8

    open var scale: CGFloat {
        get { _scale }
        set {
            // Rebase so later movement continues from the new scale.
            let d = currentDistance
            if d > 0, newValue > 0 { baseDistance = d / newValue }
            _scale = newValue
            lastSample = nil
            _velocity = 0
        }
    }

    /// Scale factor per second.
    open var velocity: CGFloat { _velocity }

    private var liveTouches: [UITouch] { _touches.filter { $0.phase != .ended && $0.phase != .cancelled } }

    private var currentDistance: CGFloat {
        let live = liveTouches
        guard live.count >= 2 else { return 0 }
        let a = live[0]._location, b = live[1]._location
        return hypot(a.x - b.x, a.y - b.y)
    }

    open override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
        _lastTouches = _touches
        guard liveTouches.count >= 2 else { return }
        if state == .possible {
            baseDistance = currentDistance
            _scale = 1
            lastSample = (event.timestamp, 1)
        } else {
            // Another finger: keep the scale continuous.
            scale = _scale
        }
    }

    open override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent) {
        let d = currentDistance
        guard d > 0, baseDistance > 0 else { return }
        if state == .possible {
            guard abs(d - baseDistance) > Self.hysteresis else { return }
            _scale = d / baseDistance
            sample(event.timestamp)
            state = .began
        } else if state == .began || state == .changed {
            _scale = d / baseDistance
            sample(event.timestamp)
            state = .changed
        }
    }

    open override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) {
        _lastTouches = _touches
        if liveTouches.count >= 2 {
            // A third finger lifted: measure from the two still down.
            scale = _scale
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
            let v = (_scale - last.scale) / CGFloat(time - last.time)
            // Smooth a little: touch samples arrive unevenly.
            _velocity = _velocity == 0 ? v : _velocity * 0.4 + v * 0.6
        }
        lastSample = (time, _scale)
    }

    open override func reset() {
        _scale = 1
        _velocity = 0
        baseDistance = 0
        lastSample = nil
    }

    // MARK: @generated stubs begin UIPinchGestureRecognizer
    // MARK: @generated stubs end
}
