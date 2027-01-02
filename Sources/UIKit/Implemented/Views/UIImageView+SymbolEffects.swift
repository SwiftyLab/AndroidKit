import Foundation
import CoreGraphics
import QuartzCore
@_spi(AndroidKit) import Symbols

// Symbol effects on an image view, played with view animations of the whole image: symbols are drawn as one
// image here, so per-layer effects (`byLayer`, variable color's layers, magic replace) move the whole symbol.
// Bounce and wiggle play once unless the options repeat them; pulse, breathe, rotate and variable color repeat
// until removed; scale, appear, disappear, draw on and draw off hold their end state until removed.

extension UIImageView {
    /// The playing effect's run: a new one stops the last one's loop.
    final class _SymbolEffectRun {
        let effect: any SymbolEffect
        let completion: UISymbolEffectCompletion?
        var stopped = false

        init(effect: any SymbolEffect, completion: UISymbolEffectCompletion?) {
            self.effect = effect
            self.completion = completion
        }
    }

    func _addSymbolEffect(_ effect: any SymbolEffect, options: SymbolEffectOptions, animated: Bool, completion: UISymbolEffectCompletion?) {
        _stopSymbolEffect(finished: false, restore: false)
        let run = _SymbolEffectRun(effect: effect, completion: completion)
        _symbolEffectRun = run
        let configuration = effect.configuration
        let name = configuration._name
        let speed = options._speed
        let holds = ["scale", "appear", "disappear", "drawOn", "drawOff"].contains(name)
        if holds {
            _symbolHold(name, configuration, duration: 0.3 / speed, animated: animated)
            return
        }
        let loops = ["pulse", "breathe", "rotate", "variableColor"].contains(name)
        let plays = options._plays ?? (loops ? 0 : 1)
        guard ["bounce", "wiggle", "pulse", "breathe", "rotate", "variableColor"].contains(name), animated else {
            _finishSymbolEffect(run, finished: true)
            return
        }
        _symbolPlay(run, configuration, speed: speed, delay: options._delay, remaining: plays)
    }

    func _removeSymbolEffects(animated: Bool, completion: UISymbolEffectCompletion?) {
        let effect = _symbolEffectRun?.effect
        _stopSymbolEffect(finished: false, restore: true, animated: animated)
        if let completion, let effect {
            completion(UISymbolEffectCompletionContext(effect: effect, isFinished: true, sender: self))
        }
    }

    private func _stopSymbolEffect(finished: Bool, restore: Bool, animated: Bool = false) {
        guard let run = _symbolEffectRun else { return }
        run.stopped = true
        _symbolEffectRun = nil
        if restore || !finished {
            let reset = { [self] in
                transform = .identity
                alpha = _symbolBaseAlpha ?? alpha
            }
            if animated { UIView.animate(withDuration: 0.2, animations: reset) } else { reset() }
            _symbolBaseAlpha = nil
        }
        run.completion?(UISymbolEffectCompletionContext(effect: run.effect, isFinished: false, sender: self))
    }

    private func _finishSymbolEffect(_ run: _SymbolEffectRun, finished: Bool) {
        guard !run.stopped else { return }
        run.stopped = true
        if _symbolEffectRun === run { _symbolEffectRun = nil }
        run.completion?(UISymbolEffectCompletionContext(effect: run.effect, isFinished: finished, sender: self))
    }

    /// An effect that changes the view and stays changed.
    private func _symbolHold(_ name: String, _ configuration: SymbolEffectConfiguration, duration: TimeInterval, animated: Bool) {
        if _symbolBaseAlpha == nil { _symbolBaseAlpha = alpha }
        let base = _symbolBaseAlpha ?? 1
        let down = configuration._setting("direction") == "down"
        let change: () -> Void
        switch name {
        case "scale":
            change = { [self] in transform = CGAffineTransform(scaleX: down ? 0.8 : 1.25, y: down ? 0.8 : 1.25) }
        case "appear", "drawOn":
            transform = CGAffineTransform(scaleX: 0.5, y: 0.5).translatedBy(x: 0, y: down ? -8 : 8)
            alpha = 0
            change = { [self] in transform = .identity; alpha = base }
        default:
            change = { [self] in
                transform = CGAffineTransform(scaleX: 0.5, y: 0.5).translatedBy(x: 0, y: down ? 8 : -8)
                alpha = 0
            }
        }
        if animated { UIView.animate(withDuration: duration, delay: 0, options: [.curveEaseInOut], animations: change) } else { change() }
    }

    /// One play of a moving effect, then the next until `remaining` runs out (0: until stopped).
    private func _symbolPlay(_ run: _SymbolEffectRun, _ configuration: SymbolEffectConfiguration, speed: Double, delay: Double, remaining: Int) {
        guard !run.stopped, _symbolEffectRun === run else { return }
        if _symbolBaseAlpha == nil { _symbolBaseAlpha = alpha }
        let base = _symbolBaseAlpha ?? 1
        let direction = configuration._setting("direction")
        let steps: [(TimeInterval, () -> Void)]
        switch configuration._name {
        case "bounce":
            let squash: CGFloat = direction == "down" ? 1.12 : 0.85
            let stretch: CGFloat = direction == "down" ? 0.92 : 1.1
            steps = [(0.12, { [self] in transform = CGAffineTransform(scaleX: squash, y: squash) }),
                     (0.15, { [self] in transform = CGAffineTransform(scaleX: stretch, y: stretch) }),
                     (0.12, { [self] in transform = .identity })]
        case "wiggle":
            let sideways = direction == "left" || direction == "right" || direction == "forward" || direction == "backward"
            let vertical = direction == "up" || direction == "down"
            let sign: CGFloat = direction == "left" || direction == "up" || direction == "backward" || direction == "counterClockwise" ? -1 : 1
            func swing(_ amount: CGFloat) -> CGAffineTransform {
                if sideways { return CGAffineTransform(translationX: 6 * amount * sign, y: 0) }
                if vertical { return CGAffineTransform(translationX: 0, y: 6 * amount * sign) }
                return CGAffineTransform(rotationAngle: 0.2 * amount * sign)
            }
            steps = [(0.08, { [self] in transform = swing(1) }), (0.1, { [self] in transform = swing(-1) }),
                     (0.1, { [self] in transform = swing(1) }), (0.08, { [self] in transform = .identity })]
        case "rotate":
            let sign: CGFloat = direction == "counterClockwise" ? -1 : 1
            steps = (1...4).map { quarter in
                (0.25, { [self] in transform = quarter == 4 ? .identity : CGAffineTransform(rotationAngle: sign * .pi / 2 * CGFloat(quarter)) })
            }
        case "breathe":
            steps = [(0.8, { [self] in transform = CGAffineTransform(scaleX: 1.12, y: 1.12); alpha = base * 0.8 }),
                     (0.8, { [self] in transform = .identity; alpha = base })]
        default:  // pulse, variableColor
            steps = [(0.4, { [self] in alpha = base * 0.3 }), (0.4, { [self] in alpha = base })]
        }
        _symbolSteps(run, steps[...], speed: speed) { [weak self] in
            guard let self, !run.stopped else { return }
            if remaining == 1 {
                self._symbolBaseAlpha = nil
                self._finishSymbolEffect(run, finished: true)
                return
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + delay / speed) { [weak self] in
                MainActor.assumeIsolated {
                    self?._symbolPlay(run, configuration, speed: speed, delay: delay, remaining: max(0, remaining - 1))
                }
            }
        }
    }

    private func _symbolSteps(_ run: _SymbolEffectRun, _ steps: ArraySlice<(TimeInterval, () -> Void)>, speed: Double, then: @escaping () -> Void) {
        guard let (duration, change) = steps.first, !run.stopped else { return then() }
        UIView.animate(withDuration: duration / speed, delay: 0, options: [.curveEaseInOut, .allowUserInteraction], animations: change) { [weak self] _ in
            self?._symbolSteps(run, steps.dropFirst(), speed: speed, then: then)
        }
    }
}
