import Foundation
import CoreGraphics
import QuartzCore

/// Material's indeterminate circular indicator: an arc that turns while it grows and shrinks. The motion is Compose's
/// (androidx material3's ProgressIndicator.kt), over six seconds: three turns at a steady speed, a quarter turn more
/// in 300 ms every 1.5 seconds, and the arc from a tenth of the circle to 87% and back.
@MainActor final class _IndeterminateRing: UIView {
    static let period: CFTimeInterval = 6
    private static let shortest: CGFloat = 0.1, longest: CGFloat = 0.87

    /// The arc is a stretch of a path that goes around five times, moved along it and not rotated, so that its edges are
    /// smooth at every angle. Turning takes it four times around, and the arc reaches most of a turn further.
    private static let turns = 5
    private let arc = CAShapeLayer()
    var color: UIColor = .clear { didSet { if color != oldValue { arc.strokeColor = color.cgColor } } }
    var stroke: CGFloat = 4 { didSet { if stroke != oldValue { arc.lineWidth = stroke; setNeedsLayout() } } }

    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        arc.contentsScale = layer.contentsScale
        arc.fillColor = nil
        arc.lineCap = .round
        arc.lineWidth = stroke
        arc.strokeEnd = Self.longest / CGFloat(Self.turns)
        layer.addSublayer(arc)
    }

    required init?(coder: NSCoder) { super.init(coder: coder) }

    override func layoutSubviews() {
        super.layoutSubviews()
        let side = min(bounds.width, bounds.height)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        arc.position = CGPoint(x: bounds.midX, y: bounds.midY)
        if arc.path == nil || arc.bounds.width != side || pathStroke != stroke {
            pathStroke = stroke
            arc.bounds = CGRect(x: 0, y: 0, width: side, height: side)
            let path = CGMutablePath(), radius = max(0, (side - stroke) / 2)
            for _ in 0..<Self.turns {
                path.addArc(center: CGPoint(x: side / 2, y: side / 2), radius: radius, startAngle: 0, endAngle: 2 * .pi, clockwise: false)
            }
            arc.path = path
        }
        CATransaction.commit()
    }
    private var pathStroke: CGFloat = 0

    var isSpinning = false {
        didSet {
            guard isSpinning != oldValue else { return }
            for key in ["strokeStart", "strokeEnd"] {
                if isSpinning { arc.add(Self.motion(of: key), forKey: key) } else { arc.removeAnimation(forKey: key) }
            }
        }
    }

    /// Where the arc starts, in turns, and the part of the circle it covers, at a time in seconds.
    static func position(at time: Double) -> (start: CGFloat, length: CGFloat) {
        let time = min(max(time, 0), period), quarter = min(3, (time / 1.5).rounded(.down))
        let start = time / period * 3 + (quarter + min(1, (time - quarter * 1.5) / 0.3)) / 4
        let half = period / 2
        // It shrinks with EasingStandardCubicBezier of MotionTokens (version 41.1.19).
        let grown = time <= half ? time / half
            : 1 - Double(CAMediaTimingFunction(controlPoints: 0.2, 0, 0, 1).evaluate(CGFloat((time - half) / half)))
        return (CGFloat(start), shortest + (longest - shortest) * CGFloat(grown))
    }

    /// The motion of the layer's `strokeStart` or `strokeEnd`, in steps short enough to be linear.
    static func motion(of key: String) -> CAKeyframeAnimation {
        let steps = 120
        let motion = CAKeyframeAnimation(keyPath: key)
        motion.values = (0...steps).map { step -> CGFloat in
            let (start, length) = position(at: Double(step) / Double(steps) * period)
            return (key == "strokeStart" ? start : start + length) / CGFloat(turns)
        }
        motion.duration = period
        motion.repeatCount = .infinity
        return motion
    }
}
