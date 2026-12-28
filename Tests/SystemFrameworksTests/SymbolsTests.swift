@testable import Symbols
import Testing

// Symbols' effects are values: built with modifiers, they compare and hash by what they were built with.

@Suite struct SymbolsTests {
    @Test func modifiersChangeTheConfiguration() {
        let bounce: BounceSymbolEffect = .bounce
        #expect(bounce.configuration.name == "bounce")
        #expect(bounce.up.byLayer.configuration.settings == ["direction": "up", "scope": "byLayer"])
        #expect(bounce.up != bounce.down)
        #expect(bounce.up == BounceSymbolEffect.bounce.up)
        #expect(Set([bounce.up, bounce.up, bounce.down]).count == 2)
        // A later modifier of the same kind replaces the earlier one.
        #expect(bounce.up.down == bounce.down)
        #expect(WiggleSymbolEffect.wiggle.custom(angle: 30).configuration.settings["direction"] == "angle:30.0")
        #expect(VariableColorSymbolEffect.variableColor.iterative.reversing.configuration.settings
            == ["fill": "iterative", "reversing": "true"])
    }

    @Test func everyEffectHasItsKind() {
        let effects: [any SymbolEffect] = [
            AppearSymbolEffect.appear, AutomaticSymbolEffect.automatic, BounceSymbolEffect.bounce,
            BreatheSymbolEffect.breathe, DisappearSymbolEffect.disappear, DrawOffSymbolEffect.drawOff,
            DrawOnSymbolEffect.drawOn, PulseSymbolEffect.pulse, ReplaceSymbolEffect.replace, RotateSymbolEffect.rotate,
            ScaleSymbolEffect.scale, VariableColorSymbolEffect.variableColor, WiggleSymbolEffect.wiggle,
        ]
        #expect(Set(effects.map(\.configuration.name)).count == effects.count)
        #expect(effects.allSatisfy { $0.configuration.settings.isEmpty })
    }

    @Test func protocolsSortTheEffects() {
        func isTransition(_ effect: some SymbolEffect) -> Bool { effect is any TransitionSymbolEffect }
        func isContent(_ effect: some SymbolEffect) -> Bool { effect is any ContentTransitionSymbolEffect }
        func isDiscrete(_ effect: some SymbolEffect) -> Bool { effect is any DiscreteSymbolEffect }
        #expect(isTransition(AppearSymbolEffect.appear))
        #expect(!isTransition(BounceSymbolEffect.bounce))
        #expect(isContent(ReplaceSymbolEffect.replace.magic(fallback: .downUp)))
        #expect(isDiscrete(PulseSymbolEffect.pulse))
        #expect(!isDiscrete(ScaleSymbolEffect.scale))
    }

    @Test func replaceStylesAndMagic() {
        #expect(ReplaceSymbolEffect.downUp == ReplaceSymbolEffect.replace.downUp)
        #expect(ReplaceSymbolEffect.offUp.configuration.settings["style"] == "offUp")
        let magic = ReplaceSymbolEffect.replace.byLayer.magic(fallback: .upUp)
        #expect(magic.configuration.name == "magicReplace")
        #expect(magic.configuration.settings == ["scope": "byLayer", "fallback": "upUp"])
        #expect(ReplaceSymbolEffect.replace.magic(fallback: .replace).configuration.settings["fallback"] == "automatic")
    }

    @Test func optionsChain() {
        #expect(SymbolEffectOptions.default.repetition == .automatic)
        #expect(SymbolEffectOptions.default.speed == 1)
        #expect(SymbolEffectOptions.nonRepeating.repetition == .never)
        let options = SymbolEffectOptions.speed(2).repeat(3)
        #expect(options.speed == 2)
        #expect(options.repetition == .periodic(count: 3, delay: nil))
        #expect(SymbolEffectOptions.repeat(.continuous).repetition == .continuous)
        #expect(SymbolEffectOptions.repeat(.periodic(2, delay: 0.5)).repetition == .periodic(count: 2, delay: 0.5))
        #expect(SymbolEffectOptions.repeat(.periodic).repetition == .periodic(count: nil, delay: nil))
        #expect(SymbolEffectOptions.repeat(nil) == SymbolEffectOptions.repeat(.periodic))
        #expect(SymbolEffectOptions.default != .nonRepeating)
        #expect(SymbolEffectOptions.repeat(2).nonRepeating == .nonRepeating)
    }
}

extension SymbolsTests {
    @Test func switchingScopePreservesDirectionStyleAndLayerOrder() {
        let transitions: [(any SymbolEffect, [String: String])] = [
            (AppearSymbolEffect.appear.down.up.byLayer.wholeSymbol, ["direction": "up", "scope": "wholeSymbol"]),
            (DisappearSymbolEffect.disappear.up.down.wholeSymbol.byLayer, ["direction": "down", "scope": "byLayer"]),
            (ReplaceSymbolEffect.replace.offUp.upUp.wholeSymbol, ["style": "upUp", "scope": "wholeSymbol"]),
            (BounceSymbolEffect.bounce.down.wholeSymbol, ["direction": "down", "scope": "wholeSymbol"]),
            (BreatheSymbolEffect.breathe.plain.pulse.byLayer.wholeSymbol, ["style": "pulse", "scope": "wholeSymbol"]),
            (DrawOffSymbolEffect.drawOff.byLayer.individually.reversed.wholeSymbol.nonReversed,
             ["scope": "wholeSymbol", "order": "nonReversed"]),
            (DrawOnSymbolEffect.drawOn.wholeSymbol.byLayer.individually, ["scope": "individually"]),
            (PulseSymbolEffect.pulse.byLayer.wholeSymbol, ["scope": "wholeSymbol"]),
            (RotateSymbolEffect.rotate.clockwise.byLayer.counterClockwise.wholeSymbol,
             ["direction": "counterClockwise", "scope": "wholeSymbol"]),
            (ScaleSymbolEffect.scale.wholeSymbol.byLayer, ["scope": "byLayer"]),
            (VariableColorSymbolEffect.variableColor.cumulative.nonReversing.hideInactiveLayers.dimInactiveLayers,
             ["fill": "cumulative", "reversing": "false", "inactiveLayers": "dimmed"]),
        ]
        for (effect, settings) in transitions {
            #expect(effect.configuration.settings == settings)
        }
    }

    @Test func directionalWigglesStayDistinctWhenAppliedLayerByLayer() {
        let base = WiggleSymbolEffect.wiggle.wholeSymbol
        let directions = [base.up, base.down, base.left, base.right, base.forward, base.backward, base.clockwise, base.counterClockwise]
        let names = ["up", "down", "left", "right", "forward", "backward", "clockwise", "counterClockwise"]
        for (effect, direction) in zip(directions, names) {
            #expect(effect.byLayer.configuration.settings == ["scope": "byLayer", "direction": direction])
            #expect(effect.configuration.settings["scope"] == "wholeSymbol")
        }
        #expect(Set(directions).count == names.count)
    }

    @Test func legacyRepetitionPreservesSpeedAndUsesTheDefaultDelay() {
        #expect(SymbolEffectOptions.repeating == SymbolEffectOptions.repeat(.periodic))
        #expect(SymbolEffectOptions.speed(2).repeating == SymbolEffectOptions.repeat(nil).speed(2))
    }
}
