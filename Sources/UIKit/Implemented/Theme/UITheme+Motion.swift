import Foundation
import CoreGraphics
import QuartzCore

// How UIKit's own changes move: the springs and durations of controls, transitions, ripples and scrolling. What the app
// animates itself (`UIView.animate`, its transitions) keeps the app's timing in every theme.

extension UITheme {
    /// One animation's timing: a spring, or a duration with a curve.
    ///
    /// In JSON it's `{ "stiffness": 1400, "damping": 0.9 }`, `{ "duration": 0.3, "damping": 0.82 }` or
    /// `{ "duration": 0.3, "curve": [0.2, 0, 0, 1] }`, each with a `delay` if it has one.
    public struct Animation: Sendable, Hashable, Codable {
        enum Timing: Sendable, Hashable {
            case spring(stiffness: CGFloat, damping: CGFloat)
            case settling(duration: CGFloat, damping: CGFloat)
            case curve(duration: CGFloat, [CGFloat])
        }
        var timing: Timing
        public var delay: CGFloat = 0

        /// A spring for a mass of 1, with a damping ratio: 1 doesn't bounce.
        public static func spring(stiffness: CGFloat, damping: CGFloat) -> Animation { .init(timing: .spring(stiffness: stiffness, damping: damping)) }
        /// The spring with this damping ratio that settles in `duration`, as `UIView.animate(usingSpringWithDamping:)` has.
        public static func spring(duration: CGFloat, damping: CGFloat) -> Animation { .init(timing: .settling(duration: duration, damping: damping)) }
        /// A cubic Bézier curve from (0, 0) to (1, 1) with two control points.
        public static func curve(duration: CGFloat, _ x1: CGFloat, _ y1: CGFloat, _ x2: CGFloat, _ y2: CGFloat, delay: CGFloat = 0) -> Animation {
            .init(timing: .curve(duration: duration, [x1, y1, x2, y2]), delay: delay)
        }
        /// Several Bézier curves joined: each one's control points, with the point between it and the next.
        static func path(duration: CGFloat, _ points: [CGFloat]) -> Animation { .init(timing: .curve(duration: duration, points)) }

        static func easeInOut(_ duration: CGFloat) -> Animation { .curve(duration: duration, 0.42, 0, 0.58, 1) }
        static func easeOut(_ duration: CGFloat) -> Animation { .curve(duration: duration, 0, 0, 0.58, 1) }

        /// Seconds from the start to the end, without the delay.
        public var duration: TimeInterval {
            switch timing {
            case .spring: return solver!.settlingDuration
            case .settling(let duration, _), .curve(let duration, _): return TimeInterval(duration)
            }
        }

        var solver: _SpringSolver? {
            switch timing {
            case .spring(let stiffness, let damping): return _SpringSolver(mass: 1, stiffness: stiffness, damping: 2 * damping * stiffness.squareRoot(), initialVelocity: 0)
            case .settling(let duration, let damping): return .fitting(duration: TimeInterval(duration), dampingRatio: damping, initialVelocity: 0)
            case .curve: return nil
            }
        }

        private init(timing: Timing, delay: CGFloat = 0) { (self.timing, self.delay) = (timing, delay) }

        private enum CodingKeys: String, CodingKey { case stiffness, damping, duration, curve, delay }

        public init(from decoder: Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            func number(_ key: CodingKeys, _ range: ClosedRange<CGFloat>) throws -> CGFloat {
                let value = try container.decode(CGFloat.self, forKey: key)
                guard range.contains(value) else {
                    throw DecodingError.dataCorruptedError(forKey: key, in: container, debugDescription: "\(key.rawValue) is from \(range.lowerBound) to \(range.upperBound)")
                }
                return value
            }
            delay = container.contains(.delay) ? try number(.delay, 0...10) : 0
            if container.contains(.stiffness) {
                timing = .spring(stiffness: try number(.stiffness, 1...100_000), damping: try number(.damping, 0.1...10))
            } else if container.contains(.damping) {
                timing = .settling(duration: try number(.duration, 0...10), damping: try number(.damping, 0.1...10))
            } else {
                let points = try container.decode([CGFloat].self, forKey: .curve)
                // Times go up from 0 to 1, or the curve would have two values at one time.
                let times = stride(from: 0, to: points.count, by: 2).map { points[$0] }, joints = [0] + stride(from: 2, to: times.count, by: 3).map { times[$0] } + [1]
                guard points.count % 6 == 4, points.allSatisfy({ abs($0) <= 10 }), times.allSatisfy({ 0...1 ~= $0 }), zip(joints, joints.dropFirst()).allSatisfy(<) else {
                    throw DecodingError.dataCorruptedError(forKey: .curve, in: container, debugDescription: "A curve has two control points, each with a time from 0 to 1")
                }
                timing = .curve(duration: try number(.duration, 0...10), points)
            }
        }

        public func encode(to encoder: Encoder) throws {
            var container = encoder.container(keyedBy: CodingKeys.self)
            switch timing {
            case .spring(let stiffness, let damping):
                try container.encode(stiffness, forKey: .stiffness)
                try container.encode(damping, forKey: .damping)
            case .settling(let duration, let damping):
                try container.encode(duration, forKey: .duration)
                try container.encode(damping, forKey: .damping)
            case .curve(let duration, let points):
                try container.encode(duration, forKey: .duration)
                try container.encode(points, forKey: .curve)
            }
            if delay != 0 { try container.encode(delay, forKey: .delay) }
        }
    }

    /// The motion of controls, transitions and scrolling.
    public struct Motion: Sendable, Hashable, Codable {
        /// `UISwitch`'s thumb.
        public var `switch`: Animation
        /// The corners of buttons that change when pressed or selected.
        public var buttonShape: Animation
        /// The selection in a segmented control, and the colors and corners that show a press.
        public var segment: Animation
        public var segmentPress: Animation
        /// The capsule behind the selected tab's icon.
        public var tabIndicator: Animation
        /// Whether presses spread from the finger. Otherwise the state layer fades in. Either needs an opacity in
        /// `controls.stateLayer`.
        public var ripples: Bool
        public var navigation: Navigation
        public var alert: Popup
        public var menu: Popup
        public var popover: Popup
        public var actionSheet: Sheet
        public var sheet: Sheet
        /// Between a sheet's detents, and a sheet going into place after a drag.
        public var sheetDetents: Animation
        public var sheetDrag: Animation
        public var picker: Popup
        public var overscroll: Overscroll
        public var fling: Fling
        /// Whether only fades stay where the device's animations are off (`UIAccessibility.isReduceMotionEnabled`).
        public var followsReduceMotion: Bool

        /// How something comes up over the screen and goes away.
        public struct Popup: Sendable, Hashable, Codable {
            public var enter: Animation
            public var exit: Animation
            public var fadeIn: Animation
            public var fadeOut: Animation
            /// The size it grows from and shrinks to, as a part of its own.
            public var enterScale: CGFloat
            public var exitScale: CGFloat
            /// How far below its place it starts, and how far above it ends.
            public var enterRise: CGFloat
            public var exitRise: CGFloat
            /// Whether it grows from the side that faces what it belongs to, instead of from its middle.
            public var growsFromSource: Bool
        }

        /// How something slides up from the bottom edge and back down.
        public struct Sheet: Sendable, Hashable, Codable {
            public var enter: Animation
            public var exit: Animation
        }

        /// A navigation controller's push and pop. The swipe from the edge follows the finger in every theme.
        public struct Navigation: Sendable, Hashable, Codable {
            public enum Style: String, Sendable, Hashable, Codable {
                /// The upper screen slides over the whole width, above the lower one, which moves a third of it.
                case cover
                /// Both screens move by `distance`, and the upper one fades. In right-to-left layouts they move the other way.
                case shift
            }
            public var style: Style
            public var distance: CGFloat
            public var movement: Animation
            public var fadeIn: Animation
            public var fadeOut: Animation
        }

        /// What a scroll view with `bounces` shows past its edge.
        public enum Overscroll: String, Sendable, Hashable, Codable {
            /// The content moves past the edge and springs back, and `contentOffset` with it.
            case bounce
            /// The content stretches from the edge, and `contentOffset` stays in range.
            case stretch
        }

        /// How a scroll view slows down after a fling, unless the app sets its `decelerationRate`.
        public enum Fling: String, Sendable, Hashable, Codable {
            /// `decelerationRate`, which is `.normal`.
            case exponential
            /// Android's OverScroller.
            case spline
        }
    }
}

extension UITheme.Motion {
    static let iOS = UITheme.Motion(
        switch: .spring(duration: 0.3, damping: 0.82),
        buttonShape: .spring(duration: 0.2, damping: 1),
        segment: .spring(duration: 0.3, damping: 0.85),
        segmentPress: .easeInOut(0.15),
        tabIndicator: .easeInOut(0.2),
        ripples: false,
        navigation: Navigation(style: .cover, distance: 0, movement: .easeInOut(0.35), fadeIn: .easeInOut(0.35), fadeOut: .easeInOut(0.35)),
        alert: Popup(enter: .easeOut(0.3), exit: .easeOut(0.2), fadeIn: .easeOut(0.3), fadeOut: .easeOut(0.2), enterScale: 1.15, exitScale: 1, enterRise: 0, exitRise: 0,
                     growsFromSource: false),
        menu: Popup(enter: .spring(duration: 0.45, damping: 0.78), exit: .easeInOut(0.25), fadeIn: .spring(duration: 0.45, damping: 0.78), fadeOut: .easeInOut(0.25),
                    enterScale: 0.6, exitScale: 0.8, enterRise: 0, exitRise: 0, growsFromSource: false),
        popover: Popup(enter: .easeInOut(0.25), exit: .easeInOut(0.2), fadeIn: .easeInOut(0.25), fadeOut: .easeInOut(0.2), enterScale: 1, exitScale: 1, enterRise: 0, exitRise: 0,
                       growsFromSource: false),
        actionSheet: Sheet(enter: .easeOut(0.4), exit: .easeOut(0.3)),
        sheet: Sheet(enter: .easeOut(0.45), exit: .easeOut(0.35)),
        sheetDetents: .easeOut(0.4),
        sheetDrag: .easeOut(0.35),
        picker: Popup(enter: .easeOut(0.2), exit: .easeInOut(0.15), fadeIn: .easeOut(0.2), fadeOut: .easeInOut(0.15), enterScale: 0.9, exitScale: 1, enterRise: 0, exitRise: 0,
                      growsFromSource: false),
        overscroll: .bounce,
        fling: .exponential,
        followsReduceMotion: false
    )

    // The standard motion scheme's springs, from androidx material3's generated StandardMotionTokens, and the curves of
    // MotionTokens (both without a version, read in androidx-main in December 2026).
    private static let fastSpatial = UITheme.Animation.spring(stiffness: 1400, damping: 0.9)
    private static let defaultSpatial = UITheme.Animation.spring(stiffness: 700, damping: 0.9)
    private static let fastEffects = UITheme.Animation.spring(stiffness: 3800, damping: 1)

    /// Each component's springs are the MotionSchemeKeyTokens that its source in material3 names. "AOSP" is Android's
    /// frameworks/base, master branch.
    static let material = UITheme.Motion(
        switch: fastSpatial, // Switch.kt
        buttonShape: fastSpatial, // ToggleButton.kt
        segment: fastSpatial, // ToggleButton.kt, as these are connected buttons
        segmentPress: fastSpatial,
        tabIndicator: fastSpatial, // NavigationBar.kt
        ripples: true,
        // AOSP core/res/res/anim/activity_open_enter.xml, activity_close_exit.xml and the two for the screen below: what
        // activities do, and fragments with TRANSIT_FRAGMENT_OPEN. The curve is fast_out_extra_slow_in.xml.
        navigation: Navigation(style: .shift, distance: 96,
                               movement: .path(duration: 0.45, [0.05, 0, 0.133333, 0.06, 0.166666, 0.4, 0.208333, 0.82, 0.25, 1]),
                               fadeIn: .curve(duration: 0.083, 0, 0, 1, 1, delay: 0.05), fadeOut: .curve(duration: 0.083, 0, 0, 1, 1, delay: 0.035)),
        // Material's AlertDialog is an Android dialog window: AOSP core/res/res/anim/popup_enter_material.xml and
        // popup_exit_material.xml (Animation.Material.Dialog), with the standard and standard accelerate curves.
        alert: Popup(enter: .curve(duration: 0.22, 0.2, 0, 0, 1), exit: .curve(duration: 0.15, 0.3, 0, 1, 1),
                     fadeIn: .curve(duration: 0.22, 0.2, 0, 0, 1), fadeOut: .curve(duration: 0.15, 0.3, 0, 1, 1),
                     enterScale: 1, exitScale: 1, enterRise: 20, exitRise: 10, growsFromSource: false),
        menu: popup,
        popover: popup,
        actionSheet: bottomSheet,
        sheet: bottomSheet,
        sheetDetents: defaultSpatial,
        sheetDrag: defaultSpatial,
        picker: popup,
        overscroll: .stretch,
        fling: .spline,
        followsReduceMotion: true
    )

    /// Menu.kt: ClosedScaleTarget, from the side calculateTransformOrigin finds, with FastSpatial for the size and FastEffects for the opacity.
    private static let popup = Popup(enter: fastSpatial, exit: fastSpatial, fadeIn: fastEffects, fadeOut: fastEffects, enterScale: 0.8, exitScale: 0.8, enterRise: 0, exitRise: 0,
                                     growsFromSource: true)
    /// BottomSheetScaffold.kt, showMotionSpec, hideMotionSpec and anchoredDraggableMotionSpec.
    private static let bottomSheet = Sheet(enter: defaultSpatial, exit: fastEffects)
}

extension UITheme.Motion: _CodableThemePart {}
extension UITheme.Motion.Popup: _CodableThemePart {}
extension UITheme.Motion.Sheet: _CodableThemePart {}
extension UITheme.Motion.Navigation: _CodableThemePart {}

extension UITheme {
    /// Whether movement gives way to fades.
    @MainActor var _reducesMotion: Bool { _motion(\.followsReduceMotion) && UIAccessibility.isReduceMotionEnabled }
}

extension UITheme.Motion.Popup {
    /// Where something with this frame starts from, or ends at. `source` is what it belongs to.
    func transform(entering: Bool, frame: CGRect, source: CGRect? = nil) -> CGAffineTransform {
        let scale = entering ? enterScale : exitScale, rise = entering ? enterRise : -exitRise
        var pivot = CGPoint.zero
        if growsFromSource, let source {
            func side(_ lo: CGFloat, _ hi: CGFloat, _ sourceLo: CGFloat, _ sourceHi: CGFloat) -> CGFloat {
                let at = lo >= sourceHi ? lo : hi <= sourceLo ? hi : (max(lo, sourceLo) + min(hi, sourceHi)) / 2
                return at - (lo + hi) / 2
            }
            pivot = CGPoint(x: side(frame.minX, frame.maxX, source.minX, source.maxX), y: side(frame.minY, frame.maxY, source.minY, source.maxY))
        }
        return CGAffineTransform(translationX: pivot.x * (1 - scale), y: pivot.y * (1 - scale) + rise).scaledBy(x: scale, y: scale)
    }

    /// Animates the movement and the fade, each with its own timing, and completes when both have ended.
    @MainActor func animate(entering: Bool, options: UIView.AnimationOptions = [], movement: @escaping () -> Void, fade: @escaping () -> Void, completion: (() -> Void)? = nil) {
        let move = entering ? enter : exit, fading = entering ? fadeIn : fadeOut
        let parts = move == fading ? [(move, { movement(); fade() })] : [(move, movement), (fading, fade)]
        UIView._animate(parts, options: options, completion: completion)
    }
}

extension UIView {
    /// Animates changes that each have a timing of their own, and completes when all have ended.
    static func _animate(_ parts: [(motion: UITheme.Animation, changes: () -> Void)], options: UIView.AnimationOptions = [], completion: (() -> Void)?) {
        var left = parts.count
        for part in parts {
            _animate(part.motion, options: options, animations: part.changes, completion: completion.map { completion in
                { _ in
                    left -= 1
                    if left == 0 { completion() }
                }
            })
        }
    }

    /// Animates a control's change as its theme says, or makes it at once where the theme's motion is reduced.
    func _animate(_ motion: KeyPath<UITheme.Motion, UITheme.Animation>, options: UIView.AnimationOptions, animations: () -> Void) {
        let theme = traitCollection.theme
        guard !theme._reducesMotion else { return UIView.performWithoutAnimation(animations) }
        UIView._animate(theme._motion(motion), options: options, animations: animations)
    }

    /// `animate(withDuration:)` with a theme's timing.
    static func _animate(_ motion: UITheme.Animation, options: UIView.AnimationOptions = [], animations: () -> Void, completion: ((Bool) -> Void)? = nil) {
        let context = _UIViewAnimationContext(duration: motion.duration, delay: TimeInterval(motion.delay), options: options)
        motion.apply(to: context)
        _animate(context, animations, completion)
    }
}

extension UITheme.Animation {
    private static let easeInOutPoints: [CGFloat] = [0.42, 0, 0.58, 1]

    /// Gives an animation block this timing, also inside a block of the app's. Only UIView's default curve gives way to the
    /// outer block's, as it does in `animate(withDuration:)`.
    @MainActor func apply(to context: _UIViewAnimationContext) {
        context.spring = solver
        if case .curve(_, let points) = timing {
            guard points != Self.easeInOutPoints else { return }
            context.timing = CAMediaTimingFunction._path(points)
        }
        if case .spring = timing { context.options.formUnion(.overrideInheritedDuration) }
        context.options.formUnion(.overrideInheritedCurve)
    }
}
