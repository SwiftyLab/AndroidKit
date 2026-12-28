import Foundation
import Testing
import Symbols
@testable import QuartzCore
@testable import UIKit

extension SharedStateTests {
/// Symbol effects on an image view, played as view animations.
@MainActor @Suite(.serialized) struct SymbolEffectsTests {
    private func imageView() -> UIImageView {
        let v = UIImageView(frame: CGRect(x: 0, y: 0, width: 40, height: 40))
        _ = v.layer._renderNode(at: CACurrentMediaTime())
        return v
    }

    /// Runs the animation clock `seconds` ahead, as the frame loop would.
    private func advance(_ seconds: Double) {
        let start = CACurrentMediaTime()
        var t = start
        while t < start + seconds {
            t += 1.0 / 60
            CADisplayLink._tick(timestamp: t, duration: 1.0 / 60)
            CALayer._advanceAnimations(to: t)
        }
    }

    @Test func bounceAnimatesAndCompletes() {
        let v = imageView()
        var finished: Bool?
        v.addSymbolEffect(.bounce, completion: { finished = $0.isFinished })
        #expect(v.transform != .identity)
        #expect(!(v.layer.animationKeys() ?? []).isEmpty)
        for _ in 0..<5 { advance(0.2) }
        #expect(finished == true)
        #expect(v.transform == .identity)
    }

    @Test func scaleHoldsUntilRemoved() {
        let v = imageView()
        let effect: ScaleSymbolEffect = .scale.up
        v.addSymbolEffect(effect)
        #expect(v.transform.a > 1)
        // Removing another kind leaves it.
        v.removeSymbolEffect(ofType: .pulse, animated: false)
        #expect(v.transform.a > 1)
        v.removeSymbolEffect(ofType: effect, animated: false)
        #expect(v.transform == .identity)
    }

    @Test func pulseRepeatsUntilRemovedAndRestoresAlpha() {
        let v = imageView()
        v.alpha = 0.9
        let alpha = v.alpha
        var outcomes: [Bool] = []
        v.addSymbolEffect(.pulse, completion: { outcomes.append($0.isFinished) })
        for _ in 0..<5 { advance(0.5) }
        #expect(outcomes.isEmpty)
        var removed = false
        v.removeAllSymbolEffects(animated: false)
        v.removeSymbolEffect(ofType: .pulse, animated: false, completion: { _ in removed = true })
        #expect(outcomes == [false])
        #expect(!removed)
        #expect(v.alpha == alpha)
    }

    @Test func periodicBounceWithNoCountRepeatsUntilReplaced() {
        let view = imageView()
        var outcomes: [Bool] = []
        view.addSymbolEffect(.bounce, options: .repeat(.periodic)) { outcomes.append($0.isFinished) }
        for _ in 0..<5 { advance(0.2) }
        #expect(outcomes.isEmpty)
        view.addSymbolEffect(.wiggle, options: .nonRepeating, animated: false) { outcomes.append($0.isFinished) }
        #expect(outcomes == [false, true])
        #expect(view.transform == .identity)
    }

    @Test func nonAnimatedMovingEffectsFinishAtOnce() {
        let v = imageView()
        var finished: Bool?
        v.addSymbolEffect(.wiggle, options: .repeat(2), animated: false, completion: { finished = $0.isFinished })
        #expect(finished == true)
        #expect(v.transform == .identity)
    }
}
}
