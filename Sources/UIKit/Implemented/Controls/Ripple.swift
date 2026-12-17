import Foundation
import CoreGraphics
import QuartzCore

/// What shows a press: in themes with `motion.ripples` a circle that spreads from the finger until it covers this view, and
/// otherwise the color fading in over all of it. It's clipped to its own bounds and corners, and empty at rest.
///
/// The sizes and times are those of RippleAnimation.kt in androidx's material-ripple: from 60% of the longer side to 10
/// points past the corners in 225 ms, moving to the middle. It fades in over 75 ms, and out over 150 ms once it has spread,
/// however short the tap.
@MainActor final class _Ripple: UIView {
    /// The finger that last touched the screen, and when: a press that starts soon after is that finger's.
    static var touch: (location: CGPoint, window: ObjectIdentifier, time: CFTimeInterval)?

    private static let spreadDuration = 0.225, fadeInDuration = 0.075, fadeOutDuration = 0.15
    private static let spread = UITheme.Animation.curve(duration: spreadDuration, 0.4, 0, 0.2, 1)

    private(set) var circle: UIView?
    private(set) var isPressed = false
    private var startTime: CFTimeInterval = 0
    private var presses = 0
    /// Whether it goes away after the press, instead of waiting for the next.
    private var isTemporary = false

    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        clipsToBounds = true
        alpha = 0
    }

    required init?(coder: NSCoder) { super.init(coder: coder) }

    /// The color's opacity is how much of it shows.
    func press(_ color: UIColor) {
        guard !isPressed else { return }
        isPressed = true
        presses += 1
        let opacity = color._a, fill = color.withAlphaComponent(1)
        circle?.removeFromSuperview()
        circle = nil
        guard let window, UIView.areAnimationsEnabled, traitCollection.theme._motion(\.ripples), !UIAccessibility.isReduceMotionEnabled,
              bounds.width > 0, bounds.height > 0 else {
            backgroundColor = fill
            return fade(to: opacity, duration: Self.fadeInDuration)
        }
        backgroundColor = nil
        startTime = CACurrentMediaTime()
        let center = CGPoint(x: bounds.midX, y: bounds.midY)
        var origin = center
        if let touch = Self.touch, touch.window == ObjectIdentifier(window), startTime - touch.time < 0.5 {
            let point = convert(touch.location, from: window)
            if bounds.contains(point) { origin = point }
        }
        let radius = hypot(bounds.width, bounds.height) / 2 + 10
        let circle = UIView(frame: CGRect(x: 0, y: 0, width: radius * 2, height: radius * 2))
        circle.isUserInteractionEnabled = false
        circle.backgroundColor = fill
        circle.layer.cornerRadius = radius
        self.circle = circle
        UIView.performWithoutAnimation {
            let scale = max(bounds.width, bounds.height) * 0.3 / radius
            circle.center = origin
            circle.transform = CGAffineTransform(scaleX: scale, y: scale)
            addSubview(circle)
            layer.removeAnimation(forKey: "opacity")
            alpha = 0
        }
        UIView._animate(Self.spread, options: .allowUserInteraction) { circle.transform = .identity }
        UIView.animate(withDuration: Self.spreadDuration, delay: 0, options: [.allowUserInteraction, .curveLinear]) { circle.center = center }
        fade(to: opacity, duration: Self.fadeInDuration)
    }

    func release() {
        guard isPressed else { return }
        isPressed = false
        let press = presses, left = circle == nil ? 0 : max(0, Self.spreadDuration - (CACurrentMediaTime() - startTime))
        // A quick tap shows all of the color at once, for the rest of the time the circle spreads.
        if left > 0 { layer.removeAnimation(forKey: "opacity") }
        fade(to: 0, duration: Self.fadeOutDuration, delay: left) { [weak self] in
            guard let self, self.presses == press, !self.isPressed else { return }
            self.clear()
        }
    }

    private func clear() {
        circle?.removeFromSuperview()
        circle = nil
        if isTemporary { removeFromSuperview() }
    }

    /// Off screen it ends at once, so a reused row doesn't show the press of the row it was.
    override func didMoveToWindow() {
        super.didMoveToWindow()
        guard window == nil, isPressed || circle != nil || !(layer.animationKeys() ?? []).isEmpty else { return }
        isPressed = false
        presses += 1
        layer.removeAllAnimations()
        alpha = 0
        clear()
    }

    private func fade(to alpha: CGFloat, duration: TimeInterval, delay: TimeInterval = 0, completion: (() -> Void)? = nil) {
        guard window != nil else { self.alpha = alpha; completion?(); return }
        UIView.animate(withDuration: duration, delay: delay, options: [.beginFromCurrentState, .allowUserInteraction, .curveLinear],
                       animations: { self.alpha = alpha }, completion: { _ in completion?() })
    }

    // MARK: Without a place of its own

    /// Shows a press of `view`, behind `content`, with a ripple that's there only as long as it shows.
    static func press(_ view: UIView, color: UIColor, behind content: UIView? = nil) {
        let ripple = of(view) ?? _Ripple(frame: view.bounds)
        ripple.isTemporary = true
        ripple.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        UIView.performWithoutAnimation {
            ripple.frame = view.bounds
            ripple.layer.cornerRadius = view.layer._cornerRadii.map { CGFloat($0.max()) } ?? view.layer.cornerRadius
            ripple.layer.maskedCorners = view.layer.maskedCorners
            if ripple.superview !== view {
                if let content, content.superview === view { view.insertSubview(ripple, belowSubview: content) } else { view.insertSubview(ripple, at: 0) }
            }
        }
        ripple.press(color.resolvedColor(with: view.traitCollection))
    }

    static func release(_ view: UIView) { of(view)?.release() }

    static func of(_ view: UIView) -> _Ripple? { view.subviews.lazy.compactMap { $0 as? _Ripple }.first }
}
