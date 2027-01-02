// The SF Symbols effects (bounce, pulse, replace, …) as values. UIKit's `addSymbolEffect` and SwiftUI's
// `symbolEffect` take them; each effect keeps what it was built with in its `configuration`, so effects compare and
// hash by their settings, as on iOS.

import Foundation

/// An effect a symbol image can play.
public protocol SymbolEffect: Hashable, Sendable {
    /// What the effect was built with: its kind and the modifiers applied to it.
    var configuration: SymbolEffectConfiguration { get }
}

/// An effect that plays once each time it's triggered.
public protocol DiscreteSymbolEffect: SymbolEffect {}

/// An effect that keeps playing, or keeps its end state, while it's active.
public protocol IndefiniteSymbolEffect: SymbolEffect {}

/// An effect that shows or hides a symbol.
public protocol TransitionSymbolEffect: SymbolEffect {}

/// An effect that changes one symbol into another.
public protocol ContentTransitionSymbolEffect: SymbolEffect {}

/// An effect's kind and settings, which make two effects equal or not.
public struct SymbolEffectConfiguration: Hashable, Sendable {
    /// The effect's kind, e.g. "bounce".
    var name: String
    /// The modifiers applied, e.g. "direction": "up", "scope": "byLayer".
    var settings: [String: String]

    init(_ name: String, settings: [String: String] = [:]) {
        self.name = name
        self.settings = settings
    }

    /// The effect's kind, for the frameworks that play effects.
    @_spi(AndroidKit) public var _name: String { name }
    /// A modifier's value ("direction", "scope", "style", …), for the frameworks that play effects.
    @_spi(AndroidKit) public func _setting(_ key: String) -> String? { settings[key] }
}

/// How an effect plays: how fast, and whether and how it repeats.
public struct SymbolEffectOptions: Hashable, Sendable {
    /// How the effect repeats.
    enum Repetition: Hashable, Sendable {
        /// The effect's own behavior.
        case automatic
        case never
        /// A number of times (nil: indefinitely), with a pause between them.
        case periodic(count: Int?, delay: Double?)
        /// Without a pause, indefinitely.
        case continuous
    }

    var repetition: Repetition = .automatic
    var speed: Double = 1

    init() {}

    /// How many times to play: nil for the effect's own behavior, 0 for until it's removed.
    @_spi(AndroidKit) public var _plays: Int? {
        switch repetition {
        case .automatic: nil
        case .never: 1
        case .periodic(let count, _): count.map { max(1, $0) } ?? 0
        case .continuous: 0
        }
    }
    /// The pause between plays, in seconds.
    @_spi(AndroidKit) public var _delay: Double {
        if case .periodic(_, let delay?) = repetition { return max(0, delay) }
        if case .continuous = repetition { return 0 }
        return 0.25
    }
    /// How many times as fast as usual.
    @_spi(AndroidKit) public var _speed: Double { speed > 0 ? speed : 1 }

    /// The effect's own speed and repetition.
    public static var `default`: SymbolEffectOptions { SymbolEffectOptions() }

    /// Plays once.
    public static var nonRepeating: SymbolEffectOptions { SymbolEffectOptions().nonRepeating }
    /// These options, playing once.
    public var nonRepeating: SymbolEffectOptions { repeating(.never) }

    /// Repeats `count` times, or indefinitely when it's nil.
    public static func `repeat`(_ count: Int?) -> SymbolEffectOptions { SymbolEffectOptions().repeat(count) }
    /// These options, repeating `count` times, or indefinitely when it's nil.
    public func `repeat`(_ count: Int?) -> SymbolEffectOptions { repeating(.periodic(count: count, delay: nil)) }

    /// Repeats as `behavior` says.
    public static func `repeat`(_ behavior: SymbolEffectOptions.RepeatBehavior) -> SymbolEffectOptions {
        SymbolEffectOptions().repeat(behavior)
    }
    /// These options, repeating as `behavior` says.
    public func `repeat`(_ behavior: SymbolEffectOptions.RepeatBehavior) -> SymbolEffectOptions { repeating(behavior.repetition) }

    /// Plays `speed` times as fast as usual.
    public static func speed(_ speed: Double) -> SymbolEffectOptions { SymbolEffectOptions().speed(speed) }
    /// These options, `speed` times as fast as usual.
    public func speed(_ speed: Double) -> SymbolEffectOptions {
        var copy = self
        copy.speed = speed
        return copy
    }

    @available(*, deprecated, message: "Use repeat(.continuous) or repeat(.periodic)")
    public static var repeating: SymbolEffectOptions { SymbolEffectOptions().repeating(.periodic(count: nil, delay: nil)) }
    @available(*, deprecated, message: "Use repeat(.continuous) or repeat(.periodic)")
    public var repeating: SymbolEffectOptions { repeating(.periodic(count: nil, delay: nil)) }

    private func repeating(_ repetition: Repetition) -> SymbolEffectOptions {
        var copy = self
        copy.repetition = repetition
        return copy
    }

    /// How an effect repeats.
    public struct RepeatBehavior {
        let repetition: Repetition

        /// Over and over, without a pause.
        public static var continuous: SymbolEffectOptions.RepeatBehavior { RepeatBehavior(repetition: .continuous) }
        /// Over and over, with the effect's usual pause between plays.
        public static var periodic: SymbolEffectOptions.RepeatBehavior { periodic() }
        /// `count` times (nil: indefinitely), waiting `delay` seconds (nil: the usual pause) between plays.
        public static func periodic(_ count: Int? = nil, delay: Double? = nil) -> SymbolEffectOptions.RepeatBehavior {
            RepeatBehavior(repetition: .periodic(count: count, delay: delay))
        }
    }
}

/// Changes one symbol into the next: the old one goes away and the new one comes in.
public struct ReplaceSymbolEffect: SymbolEffect, ContentTransitionSymbolEffect {
    var _configuration: SymbolEffectConfiguration

    init(style: String? = nil) {
        _configuration = SymbolEffectConfiguration("replace", settings: style.map { ["style": $0] } ?? [:])
    }

    private func with(_ key: String, _ value: String) -> Self {
        var copy = self
        copy._configuration.settings[key] = value
        return copy
    }

    public var configuration: SymbolEffectConfiguration { _configuration }
    /// The old symbol goes down and the new one comes up.
    public var downUp: ReplaceSymbolEffect { with("style", "downUp") }
    /// The old symbol fades off and the new one comes up.
    public var offUp: ReplaceSymbolEffect { with("style", "offUp") }
    /// Both symbols go up.
    public var upUp: ReplaceSymbolEffect { with("style", "upUp") }
    public var byLayer: ReplaceSymbolEffect { with("scope", "byLayer") }
    public var wholeSymbol: ReplaceSymbolEffect { with("scope", "wholeSymbol") }
}

extension ReplaceSymbolEffect {
    public static var downUp: ReplaceSymbolEffect { ReplaceSymbolEffect(style: "downUp") }
    public static var offUp: ReplaceSymbolEffect { ReplaceSymbolEffect(style: "offUp") }
    public static var upUp: ReplaceSymbolEffect { ReplaceSymbolEffect(style: "upUp") }

    /// Morphs the parts the two symbols share, and uses `fallback` where they share none.
    public func magic(fallback: ReplaceSymbolEffect) -> ReplaceSymbolEffect.MagicReplace {
        MagicReplace(fallback: fallback, base: self)
    }

    /// A replace that morphs what the two symbols have in common.
    public struct MagicReplace: SymbolEffect, ContentTransitionSymbolEffect {
        var _configuration: SymbolEffectConfiguration

        init(fallback: ReplaceSymbolEffect, base: ReplaceSymbolEffect) {
            var settings = base._configuration.settings
            settings["fallback"] = fallback._configuration.settings["style"] ?? "automatic"
            _configuration = SymbolEffectConfiguration("magicReplace", settings: settings)
        }

        public var configuration: SymbolEffectConfiguration { _configuration }
    }
}

extension SymbolEffect where Self == ReplaceSymbolEffect {
    public static var replace: ReplaceSymbolEffect { ReplaceSymbolEffect() }
}

/// Makes a symbol, or its layers, appear: scaled up into place, by default.
public struct AppearSymbolEffect: SymbolEffect, TransitionSymbolEffect, IndefiniteSymbolEffect {
    var _configuration: SymbolEffectConfiguration

    init() { _configuration = SymbolEffectConfiguration("appear") }

    private func with(_ key: String, _ value: String) -> Self {
        var copy = self
        copy._configuration.settings[key] = value
        return copy
    }

    public var configuration: SymbolEffectConfiguration { _configuration }
    public var up: AppearSymbolEffect { with("direction", "up") }
    public var down: AppearSymbolEffect { with("direction", "down") }
    public var byLayer: AppearSymbolEffect { with("scope", "byLayer") }
    public var wholeSymbol: AppearSymbolEffect { with("scope", "wholeSymbol") }
}

extension SymbolEffect where Self == AppearSymbolEffect {
    public static var appear: AppearSymbolEffect { AppearSymbolEffect() }
}

/// The transition the system picks for the symbols on each side of a change.
public struct AutomaticSymbolEffect: SymbolEffect, TransitionSymbolEffect, ContentTransitionSymbolEffect {
    var _configuration: SymbolEffectConfiguration

    init() { _configuration = SymbolEffectConfiguration("automatic") }

    private func with(_ key: String, _ value: String) -> Self {
        var copy = self
        copy._configuration.settings[key] = value
        return copy
    }

    public var configuration: SymbolEffectConfiguration { _configuration }
}

extension SymbolEffect where Self == AutomaticSymbolEffect {
    public static var automatic: AutomaticSymbolEffect { AutomaticSymbolEffect() }
}

/// Bounces a symbol, or its layers one after another, once per trigger.
public struct BounceSymbolEffect: SymbolEffect, IndefiniteSymbolEffect, DiscreteSymbolEffect {
    var _configuration: SymbolEffectConfiguration

    init() { _configuration = SymbolEffectConfiguration("bounce") }

    private func with(_ key: String, _ value: String) -> Self {
        var copy = self
        copy._configuration.settings[key] = value
        return copy
    }

    public var configuration: SymbolEffectConfiguration { _configuration }
    public var up: BounceSymbolEffect { with("direction", "up") }
    public var down: BounceSymbolEffect { with("direction", "down") }
    public var byLayer: BounceSymbolEffect { with("scope", "byLayer") }
    public var wholeSymbol: BounceSymbolEffect { with("scope", "wholeSymbol") }
}

extension SymbolEffect where Self == BounceSymbolEffect {
    public static var bounce: BounceSymbolEffect { BounceSymbolEffect() }
}

/// Makes a symbol grow and shrink, or fade, gently while it's active.
public struct BreatheSymbolEffect: SymbolEffect, IndefiniteSymbolEffect, DiscreteSymbolEffect {
    var _configuration: SymbolEffectConfiguration

    init() { _configuration = SymbolEffectConfiguration("breathe") }

    private func with(_ key: String, _ value: String) -> Self {
        var copy = self
        copy._configuration.settings[key] = value
        return copy
    }

    public var configuration: SymbolEffectConfiguration { _configuration }
    public var plain: BreatheSymbolEffect { with("style", "plain") }
    public var pulse: BreatheSymbolEffect { with("style", "pulse") }
    public var byLayer: BreatheSymbolEffect { with("scope", "byLayer") }
    public var wholeSymbol: BreatheSymbolEffect { with("scope", "wholeSymbol") }
}

extension SymbolEffect where Self == BreatheSymbolEffect {
    public static var breathe: BreatheSymbolEffect { BreatheSymbolEffect() }
}

/// Makes a symbol, or its layers, go away: scaled down out of sight, by default.
public struct DisappearSymbolEffect: SymbolEffect, TransitionSymbolEffect, IndefiniteSymbolEffect {
    var _configuration: SymbolEffectConfiguration

    init() { _configuration = SymbolEffectConfiguration("disappear") }

    private func with(_ key: String, _ value: String) -> Self {
        var copy = self
        copy._configuration.settings[key] = value
        return copy
    }

    public var configuration: SymbolEffectConfiguration { _configuration }
    public var up: DisappearSymbolEffect { with("direction", "up") }
    public var down: DisappearSymbolEffect { with("direction", "down") }
    public var byLayer: DisappearSymbolEffect { with("scope", "byLayer") }
    public var wholeSymbol: DisappearSymbolEffect { with("scope", "wholeSymbol") }
}

extension SymbolEffect where Self == DisappearSymbolEffect {
    public static var disappear: DisappearSymbolEffect { DisappearSymbolEffect() }
}

/// Erases a symbol along its strokes, as if drawn backwards.
public struct DrawOffSymbolEffect: SymbolEffect, TransitionSymbolEffect, IndefiniteSymbolEffect {
    var _configuration: SymbolEffectConfiguration

    init() { _configuration = SymbolEffectConfiguration("drawOff") }

    private func with(_ key: String, _ value: String) -> Self {
        var copy = self
        copy._configuration.settings[key] = value
        return copy
    }

    public var configuration: SymbolEffectConfiguration { _configuration }
    public var byLayer: DrawOffSymbolEffect { with("scope", "byLayer") }
    public var wholeSymbol: DrawOffSymbolEffect { with("scope", "wholeSymbol") }
    public var individually: DrawOffSymbolEffect { with("scope", "individually") }
    public var reversed: DrawOffSymbolEffect { with("order", "reversed") }
    public var nonReversed: DrawOffSymbolEffect { with("order", "nonReversed") }
}

extension SymbolEffect where Self == DrawOffSymbolEffect {
    public static var drawOff: DrawOffSymbolEffect { DrawOffSymbolEffect() }
}

/// Draws a symbol along its strokes.
public struct DrawOnSymbolEffect: SymbolEffect, TransitionSymbolEffect, IndefiniteSymbolEffect {
    var _configuration: SymbolEffectConfiguration

    init() { _configuration = SymbolEffectConfiguration("drawOn") }

    private func with(_ key: String, _ value: String) -> Self {
        var copy = self
        copy._configuration.settings[key] = value
        return copy
    }

    public var configuration: SymbolEffectConfiguration { _configuration }
    public var byLayer: DrawOnSymbolEffect { with("scope", "byLayer") }
    public var wholeSymbol: DrawOnSymbolEffect { with("scope", "wholeSymbol") }
    public var individually: DrawOnSymbolEffect { with("scope", "individually") }
}

extension SymbolEffect where Self == DrawOnSymbolEffect {
    public static var drawOn: DrawOnSymbolEffect { DrawOnSymbolEffect() }
}

/// Fades a symbol's opacity down and up again.
public struct PulseSymbolEffect: SymbolEffect, IndefiniteSymbolEffect, DiscreteSymbolEffect {
    var _configuration: SymbolEffectConfiguration

    init() { _configuration = SymbolEffectConfiguration("pulse") }

    private func with(_ key: String, _ value: String) -> Self {
        var copy = self
        copy._configuration.settings[key] = value
        return copy
    }

    public var configuration: SymbolEffectConfiguration { _configuration }
    public var byLayer: PulseSymbolEffect { with("scope", "byLayer") }
    public var wholeSymbol: PulseSymbolEffect { with("scope", "wholeSymbol") }
}

extension SymbolEffect where Self == PulseSymbolEffect {
    public static var pulse: PulseSymbolEffect { PulseSymbolEffect() }
}

/// Turns a symbol, or the layers marked to rotate, around their anchor.
public struct RotateSymbolEffect: SymbolEffect, IndefiniteSymbolEffect, DiscreteSymbolEffect {
    var _configuration: SymbolEffectConfiguration

    init() { _configuration = SymbolEffectConfiguration("rotate") }

    private func with(_ key: String, _ value: String) -> Self {
        var copy = self
        copy._configuration.settings[key] = value
        return copy
    }

    public var configuration: SymbolEffectConfiguration { _configuration }
    public var clockwise: RotateSymbolEffect { with("direction", "clockwise") }
    public var counterClockwise: RotateSymbolEffect { with("direction", "counterClockwise") }
    public var byLayer: RotateSymbolEffect { with("scope", "byLayer") }
    public var wholeSymbol: RotateSymbolEffect { with("scope", "wholeSymbol") }
}

extension SymbolEffect where Self == RotateSymbolEffect {
    public static var rotate: RotateSymbolEffect { RotateSymbolEffect() }
}

/// Scales a symbol up or down and keeps it there while it's active.
public struct ScaleSymbolEffect: SymbolEffect, IndefiniteSymbolEffect {
    var _configuration: SymbolEffectConfiguration

    init() { _configuration = SymbolEffectConfiguration("scale") }

    private func with(_ key: String, _ value: String) -> Self {
        var copy = self
        copy._configuration.settings[key] = value
        return copy
    }

    public var configuration: SymbolEffectConfiguration { _configuration }
    public var up: ScaleSymbolEffect { with("direction", "up") }
    public var down: ScaleSymbolEffect { with("direction", "down") }
    public var byLayer: ScaleSymbolEffect { with("scope", "byLayer") }
    public var wholeSymbol: ScaleSymbolEffect { with("scope", "wholeSymbol") }
}

extension SymbolEffect where Self == ScaleSymbolEffect {
    public static var scale: ScaleSymbolEffect { ScaleSymbolEffect() }
}

/// Lights a symbol's variable layers one after another.
public struct VariableColorSymbolEffect: SymbolEffect, IndefiniteSymbolEffect, DiscreteSymbolEffect {
    var _configuration: SymbolEffectConfiguration

    init() { _configuration = SymbolEffectConfiguration("variableColor") }

    private func with(_ key: String, _ value: String) -> Self {
        var copy = self
        copy._configuration.settings[key] = value
        return copy
    }

    public var configuration: SymbolEffectConfiguration { _configuration }
    public var iterative: VariableColorSymbolEffect { with("fill", "iterative") }
    public var cumulative: VariableColorSymbolEffect { with("fill", "cumulative") }
    public var reversing: VariableColorSymbolEffect { with("reversing", "true") }
    public var nonReversing: VariableColorSymbolEffect { with("reversing", "false") }
    public var hideInactiveLayers: VariableColorSymbolEffect { with("inactiveLayers", "hidden") }
    public var dimInactiveLayers: VariableColorSymbolEffect { with("inactiveLayers", "dimmed") }
}

extension SymbolEffect where Self == VariableColorSymbolEffect {
    public static var variableColor: VariableColorSymbolEffect { VariableColorSymbolEffect() }
}

/// Moves a symbol back and forth in a direction, or rocks it around its center.
public struct WiggleSymbolEffect: SymbolEffect, IndefiniteSymbolEffect, DiscreteSymbolEffect {
    var _configuration: SymbolEffectConfiguration

    init() { _configuration = SymbolEffectConfiguration("wiggle") }

    private func with(_ key: String, _ value: String) -> Self {
        var copy = self
        copy._configuration.settings[key] = value
        return copy
    }

    public var configuration: SymbolEffectConfiguration { _configuration }
    public var up: WiggleSymbolEffect { with("direction", "up") }
    public var down: WiggleSymbolEffect { with("direction", "down") }
    public var left: WiggleSymbolEffect { with("direction", "left") }
    public var right: WiggleSymbolEffect { with("direction", "right") }
    public var forward: WiggleSymbolEffect { with("direction", "forward") }
    public var backward: WiggleSymbolEffect { with("direction", "backward") }
    public var clockwise: WiggleSymbolEffect { with("direction", "clockwise") }
    public var counterClockwise: WiggleSymbolEffect { with("direction", "counterClockwise") }
    public var byLayer: WiggleSymbolEffect { with("scope", "byLayer") }
    public var wholeSymbol: WiggleSymbolEffect { with("scope", "wholeSymbol") }
    /// Wiggles along a line at `angle` degrees.
    public func custom(angle: Double) -> WiggleSymbolEffect { with("direction", "angle:\(angle)") }
}

extension SymbolEffect where Self == WiggleSymbolEffect {
    public static var wiggle: WiggleSymbolEffect { WiggleSymbolEffect() }
}
