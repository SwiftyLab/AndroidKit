import Foundation
import CoreGraphics
import QuartzCore

// Android's scrolling, for themes that have it (`UITheme.motion`): the stretch past an edge and the slowing down after a
// fling. Formulas and numbers are from AOSP's frameworks/base (master branch, December 2026).

/// One axis of the stretch past an edge, after core/java/android/widget/EdgeEffect.java.
struct _EdgeStretch {
    /// How far the finger is past the edge, as a part of the scroll view's size: up to -1 at the start, 1 at the end.
    private(set) var distance: CGFloat = 0
    /// Pixels per second, as Android's numbers are for pixels.
    private var velocity: CGFloat = 0

    private static let naturalFrequency: CGFloat = 24.657, dampingRatio: CGFloat = 0.98
    /// Below these the stretch goes straight to its end, as the spring would take long over the last pixels.
    private static let linearVelocity: CGFloat = 200, linearDistance: CGFloat = 8

    var isActive: Bool { distance != 0 || velocity != 0 }

    /// A finger holds it at `distance`.
    mutating func pull(to distance: CGFloat) {
        self.distance = min(max(distance, -1), 1)
        velocity = 0
    }

    /// A fling reached the edge at `velocity` points per second (onAbsorb).
    mutating func absorb(_ velocity: CGFloat, scale: CGFloat) { self.velocity = velocity * scale * 13 }

    /// Springs back for `dt` seconds. `size` is the scroll view's, in pixels.
    mutating func step(_ dt: CGFloat, size: CGFloat) {
        guard isActive, dt > 0 else { return }
        guard size > 0 else { self = _EdgeStretch(); return }
        // It's the same at both edges, so it's worked out for the one at the end.
        let side: CGFloat = distance != 0 ? (distance < 0 ? -1 : 1) : (velocity < 0 ? -1 : 1)
        var d = distance * side, v = velocity * side
        defer { (distance, velocity) = (d * side, v * side) }
        if v < 0, v >= -Self.linearVelocity, d * size < Self.linearDistance {
            v = -Self.linearVelocity
            d += v * dt / size
            if d <= 0 { (d, v) = (0, 0) }
            return
        }
        let w = Self.naturalFrequency, z = Self.dampingRatio, damped = w * (1 - z * z).squareRoot()
        let c = d * size, s = (z * w * c + v) / damped, decay = exp(-z * w * dt)
        let x = decay * (c * cos(damped * dt) + s * sin(damped * dt))
        v = -z * w * x + decay * damped * (s * cos(damped * dt) - c * sin(damped * dt))
        d = x / size
        if d > 1 { (d, v) = (1, 0) }
        // It never passes the edge to the other side.
        if d < 0 || x < 0.001 && abs(v) < 0.01 { (d, v) = (0, 0) }
    }

    /// How much larger the content is, as a part of its size (dampStretchVector).
    var intensity: CGFloat {
        let d = abs(distance)
        return 0.016 * d + 0.016 * (1 - exp(-d * CGFloat(M_E) / 0.33))
    }
}

/// The path of a fling, after SplineOverScroller in core/java/android/widget/OverScroller.java.
struct _SplineFling {
    /// Points from the start to where it stops, and the seconds it takes.
    let distance: CGFloat
    let duration: CGFloat
    private(set) var elapsed: CGFloat = 0

    /// `velocity` is in points per second, up to the 8000 that ViewConfiguration allows.
    init(velocity: CGFloat) {
        // ViewConfiguration's SCROLL_FRICTION times the physical coefficient: g in inches, at 160 points to the inch. Android's
        // pixel density cancels out.
        let friction: CGFloat = 0.015 * (9.80665 * 39.37 * 160 * 0.84)
        let speed = min(abs(velocity), 8000), rate: CGFloat = log(0.78) / log(0.9)
        guard speed > 0 else { (distance, duration) = (0, 0); return }
        let deceleration = log(0.35 * speed / friction)
        distance = friction * exp(rate / (rate - 1) * deceleration) * (velocity < 0 ? -1 : 1)
        duration = exp(deceleration / (rate - 1))
    }

    /// SPLINE_POSITION: the part of the distance behind it at each hundredth of the time.
    private static let positions: [CGFloat] = (0...100).map { i in
        let time = CGFloat(i) / 100
        guard i < 100 else { return 1 }
        var lo: CGFloat = 0, hi: CGFloat = 1, x: CGFloat = 0
        for _ in 0..<40 {
            x = (lo + hi) / 2
            let t = 3 * x * (1 - x) * ((1 - x) * 0.175 + x * 0.35) + x * x * x
            if t > time { hi = x } else { lo = x }
        }
        return 3 * x * (1 - x) * ((1 - x) * 0.5 + x) + x * x * x
    }

    /// The part of the distance behind it, and points per second, at this moment.
    private var now: (part: CGFloat, velocity: CGFloat) {
        guard elapsed < duration else { return (1, 0) }
        let t = elapsed / duration * 100, i = min(Int(t), 99)
        let slope = Self.positions[i + 1] - Self.positions[i]
        return (Self.positions[i] + (t - CGFloat(i)) * slope, slope * 100 * distance / duration)
    }
    var velocity: CGFloat { now.velocity }
    var isDone: Bool { elapsed >= duration }

    /// Goes on for `dt` seconds, and returns how far that moves.
    mutating func advance(_ dt: CGFloat) -> CGFloat {
        let from = now.part
        elapsed = min(elapsed + dt, duration)
        return (now.part - from) * distance
    }
}
