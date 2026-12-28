import Foundation
import Testing
@testable import QuartzCore
@testable import UIKit

extension SharedStateTests {
    @MainActor @Suite struct AnimationCompletionEventTests {
        private final class Observer: NSObject, SelectorPerforming {
            var events: [String] = []
            func perform(_ selector: Selector, with object: Any?) {
                if let id = object as? String { events.append(selector.name + id) }
            }
        }

        private func tile() -> UIView {
            let tile = UIView(frame: CGRect(x: 0, y: 0, width: 60, height: 60))
            _ = tile.layer._renderNode(at: CACurrentMediaTime())
            return tile
        }

        private func advance(frames: Int) {
            let start = CACurrentMediaTime()
            for i in 1...frames {
                let time = start + Double(i) / 60
                CADisplayLink._tick(timestamp: time, duration: 1.0 / 60)
                CALayer._advanceAnimations(to: time)
            }
        }

        @Test func legacyBatchNotifiesOnceAfterTheLastLayerFinishes() {
            let a = tile()
            let b = tile()
            let observer = Observer()
            UIView.beginAnimations("cards", context: nil)
            UIView.setAnimationDuration(0.4)
            UIView.setAnimationDelegate(observer)
            UIView.setAnimationWillStart("start:")
            UIView.setAnimationDidStop("end:")
            a.center.x = 90
            b.alpha = 0.5
            UIView.commitAnimations()
            #expect(observer.events == ["start:cards"])
            advance(frames: 40)
            #expect(observer.events == ["start:cards", "end:cards"])
            #expect(a.layer.animationKeys() == nil && b.layer.animationKeys() == nil)
        }

        @Test func immediateKeyframesReportSuccessWithoutInstallingLayerAnimations() async {
            let view = tile()
            for disabled in [false, true] {
                let completed = await withCheckedContinuation { continuation in
                    let run = {
                        UIView.animateKeyframes(withDuration: disabled ? 2 : 0, delay: 0) {
                            UIView.addKeyframe(withRelativeStartTime: 0, relativeDuration: 1) {
                                view.center.x += 20
                            }
                        } completion: { finished in
                            continuation.resume(returning: finished)
                        }
                    }
                    if disabled { UIView.performWithoutAnimation(run) } else { run() }
                }
                #expect(completed && view.layer.animationKeys() == nil)
            }
            #expect(view.center.x == 70)
        }

        @Test func aPhysicalSpringSettlesOnceAndReleasesTheInteractionBlock() {
            let view = tile()
            let timing = UISpringTimingParameters(mass: 1, stiffness: 220, damping: 18,
                                                  initialVelocity: CGVector(dx: 0.2, dy: 0))
            let animator = UIViewPropertyAnimator(duration: 0.6, timingParameters: timing)
            animator.isUserInteractionEnabled = false
            var positions: [UIViewAnimatingPosition] = []
            animator.addAnimations { view.center.x = 130 }
            animator.addCompletion { positions.append($0) }
            animator.startAnimation()
            #expect(view._isInteractionBlockedByAnimation)
            advance(frames: 150)
            #expect(positions == [.end])
            #expect(view.center.x == 130 && !view._isInteractionBlockedByAnimation)
        }

        @Test func abandoningAPausedAnimationRemovesAllInteractionBlocks() async {
            let view = tile()
            var animator: UIViewPropertyAnimator? = UIViewPropertyAnimator(duration: 1, curve: .linear) {
                view.alpha = 0.5
                view.center.x = 90
            }
            animator?.isUserInteractionEnabled = false
            animator?.fractionComplete = 0.4
            #expect(view._isInteractionBlockedByAnimation)
            weak var released = animator
            animator = nil
            // On Android deinitialization enqueues the unblocking work on the main queue.
            await withCheckedContinuation { continuation in
                DispatchQueue.main.async { continuation.resume() }
            }
            #expect(released == nil && !view._isInteractionBlockedByAnimation)
            #expect(view.layer.animationKeys() == nil)
        }
    }
}
