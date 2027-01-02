import Foundation
import Testing
@testable import QuartzCore
@testable import UIKit

extension SharedStateTests {
/// UIView's animation API, UIViewPropertyAnimator, visual effect views, UIKit Dynamics and UIUpdateLink.
@MainActor @Suite(.serialized) struct ViewAnimationTests {
    private func view() -> UIView {
        let v = UIView(frame: CGRect(x: 0, y: 0, width: 100, height: 100))
        _ = v.layer._renderNode(at: CACurrentMediaTime())
        return v
    }

    /// Runs the animation clock `seconds` ahead (with display link ticks), as the frame loop would.
    private func advance(_ seconds: Double, from start: CFTimeInterval = CACurrentMediaTime()) {
        var t = start
        while t < start + seconds {
            t += 1.0 / 60
            CADisplayLink._tick(timestamp: t, duration: 1.0 / 60)
            CALayer._advanceAnimations(to: t)
        }
    }

    private func presentedX(_ v: UIView, _ time: CFTimeInterval) -> CGFloat {
        (v.layer._presented("position", time) as? CGPoint)?.x ?? v.layer.position.x
    }

    @Test func animatePositionIsAdditiveAndCompletes() {
        let v = view()
        var finished: Bool?
        let start = CACurrentMediaTime()
        UIView.animate(withDuration: 1, delay: 0, options: [.curveLinear], animations: {
            v.center = CGPoint(x: 150, y: 50)
        }, completion: { finished = $0 })
        // The model is final; on screen it's on its way.
        #expect(v.center.x == 150)
        let keys = v.layer.animationKeys() ?? []
        #expect(keys.contains { $0.hasPrefix("position-") })
        let mid = presentedX(v, start + 0.5)
        #expect(mid > 90 && mid < 110)
        advance(1.2, from: start)
        #expect(finished == true)
        #expect(v.layer.animationKeys() == nil)
    }

    @Test func interruptedAnimationsCompleteUnfinished() {
        let v = view()
        var finished: Bool?
        UIView.animate(withDuration: 1, animations: { v.alpha = 0 }, completion: { finished = $0 })
        v.layer.removeAllAnimations()
        advance(0.05)
        #expect(finished == false)
    }

    @Test func retargetingBlendsFromWhereTheViewIs() {
        let v = view()
        let start = CACurrentMediaTime()
        UIView.animate(withDuration: 1, delay: 0, options: [.curveLinear], animations: { v.center.x = 150 })
        UIView.animate(withDuration: 1, delay: 0, options: [.curveLinear], animations: { v.center.x = 50 })
        // Both animations run: at the start, the view is still where it was.
        #expect(abs(presentedX(v, start) - 50) < 2)
        #expect((v.layer.animationKeys() ?? []).count == 2)
    }

    @Test func springAnimationsUseASpring() {
        let v = view()
        UIView.animate(withDuration: 0.5, delay: 0, usingSpringWithDamping: 0.5, initialSpringVelocity: 0, options: [],
                       animations: { v.center.x = 200 })
        let key = v.layer.animationKeys()?.first ?? ""
        #expect(v.layer.animation(forKey: key) is CASpringAnimation)
        let w = view()
        UIView.animate(springDuration: 0.4, bounce: 0.3, animations: { w.alpha = 0.5 })
        #expect(w.layer.animation(forKey: "opacity") is CASpringAnimation)
    }

    @Test func nestedBlocksInheritDuration() {
        let v = view()
        var inner: TimeInterval = 0
        UIView.animate(withDuration: 2, animations: {
            UIView.animate(withDuration: 0.1, animations: {
                inner = UIView.inheritedAnimationDuration
                v.alpha = 0.5
            })
        })
        #expect(inner == 2)
        #expect(v.layer.animation(forKey: "opacity")?.duration == 2)
        #expect(UIView.inheritedAnimationDuration == 0)
    }

    @Test func optionsSetRepeatAndAutoreverse() {
        let v = view()
        UIView.animate(withDuration: 1, delay: 0.5, options: [.repeat, .autoreverse], animations: { v.alpha = 0 })
        let a = v.layer.animation(forKey: "opacity")
        #expect(a?.repeatCount == .infinity)
        #expect(a?.autoreverses == true)
        #expect(a?.fillMode == .backwards)
        let w = view()
        UIView.animate(withDuration: 1, animations: {
            UIView.modifyAnimations(withRepeatCount: 3, autoreverses: true) { w.alpha = 0 }
        })
        #expect(w.layer.animation(forKey: "opacity")?.repeatCount == 3)
    }

    @Test func performWithoutAnimationAndDisabledAnimations() {
        let v = view()
        UIView.animate(withDuration: 1, animations: {
            UIView.performWithoutAnimation { v.alpha = 0.5 }
        })
        #expect(v.layer.animationKeys() == nil)
        UIView.setAnimationsEnabled(false)
        defer { UIView.setAnimationsEnabled(true) }
        #expect(!UIView.areAnimationsEnabled)
        UIView.animate(withDuration: 1, animations: { v.alpha = 0.2 })
        #expect(v.layer.animationKeys() == nil)
        #expect(abs(v.alpha - 0.2) < 1e-6)
    }

    @Test func keyframesBecomeKeyframeAnimations() {
        let v = view()
        let start = CACurrentMediaTime()
        // The curve's bits in the keyframe options make the whole animation linear.
        let linear = UIView.KeyframeAnimationOptions(rawValue: UIView.AnimationOptions.curveLinear.rawValue)
        UIView.animateKeyframes(withDuration: 1, delay: 0, options: linear, animations: {
            UIView.addKeyframe(withRelativeStartTime: 0, relativeDuration: 0.5) { v.center.x = 150 }
            UIView.addKeyframe(withRelativeStartTime: 0.5, relativeDuration: 0.5) { v.center.x = 100 }
        })
        let k = v.layer.animation(forKey: "keyframes.position") as? CAKeyframeAnimation
        #expect(k?.values?.count == 3)
        #expect(abs(presentedX(v, start + 0.5) - 150) < 2)
        #expect(abs(presentedX(v, start + 0.75) - 125) < 3)
        #expect(v.center.x == 100)
    }

    @Test func transitionsUseCATransitions() {
        let container = view()
        let a = UIView(), b = UIView()
        container.addSubview(a)
        var done = false
        UIView.transition(with: container, duration: 0.3, options: [.transitionCrossDissolve], animations: {
            a.backgroundColor = .red
        }, completion: { _ in done = true })
        #expect((container.layer.animation(forKey: "transition") as? CATransition)?.type == .fade)
        // The changes themselves don't animate.
        #expect(a.layer.animationKeys() == nil)
        advance(0.4)
        #expect(done)
        UIView.transition(from: a, to: b, duration: 0.3, options: [.transitionFlipFromLeft])
        #expect(b.superview === container && a.superview == nil)
        let flip = container.layer.animation(forKey: "transition") as? CATransition
        #expect(flip?.type.rawValue == "flip")
        #expect(flip?.subtype == .fromLeft)
    }

    @Test func flipTransitionsTurnTheOldSideThenTheNew() throws {
        let container = view()
        container.backgroundColor = .blue
        _ = container.layer._renderNode(at: CACurrentMediaTime())
        let start = CACurrentMediaTime()
        UIView.transition(with: container, duration: 1, options: [.transitionFlipFromLeft, .curveLinear], animations: {
            container.backgroundColor = .red
        })
        let early = try #require(container.layer._renderNode(at: start + 0.25))
        #expect(early.children.count == 1)
        #expect(early.children.first?.backgroundColor?.b ?? 0 > 0.5)
        #expect(early.children.first?.transform != .identity)
        let late = try #require(container.layer._renderNode(at: start + 0.75))
        #expect(late.children.first?.backgroundColor?.r ?? 0 > 0.5)
        let done = try #require(container.layer._renderNode(at: start + 2))
        #expect(done.backgroundColor?.r ?? 0 > 0.5)
    }

    @Test func deleteSystemAnimationRemovesTheViews() {
        let container = view()
        let doomed = UIView(frame: CGRect(x: 0, y: 0, width: 10, height: 10))
        container.addSubview(doomed)
        var done = false
        UIView.perform(.delete, on: [doomed], options: [], animations: nil, completion: { _ in done = true })
        #expect(doomed.superview != nil)
        advance(0.5)
        #expect(done)
        #expect(doomed.superview == nil)
    }

    @Test func animatingViewsIgnoreTouchesUnlessAllowed() {
        let root = view()
        let child = UIView(frame: CGRect(x: 0, y: 0, width: 50, height: 50))
        root.addSubview(child)
        UIView.animate(withDuration: 1, animations: { child.center.x = 30 })
        #expect(root.hitTest(CGPoint(x: 20, y: 20), with: nil) === root)
        child.layer.removeAllAnimations()
        advance(0.05)
        #expect(root.hitTest(CGPoint(x: 20, y: 20), with: nil) === child)
        UIView.animate(withDuration: 1, delay: 0, options: [.allowUserInteraction], animations: { child.center.x = 25 })
        #expect(root.hitTest(CGPoint(x: 20, y: 20), with: nil) === child)
        child.layer.removeAllAnimations()
        advance(0.05)
    }

    @Test func constraintChangesAnimateThroughLayoutIfNeeded() {
        let root = view()
        let child = UIView()
        child.translatesAutoresizingMaskIntoConstraints = false
        root.addSubview(child)
        let width = child.widthAnchor.constraint(equalToConstant: 20)
        NSLayoutConstraint.activate([
            child.leadingAnchor.constraint(equalTo: root.leadingAnchor),
            child.topAnchor.constraint(equalTo: root.topAnchor),
            child.heightAnchor.constraint(equalToConstant: 20), width,
        ])
        root.layoutIfNeeded()
        _ = child.layer._renderNode(at: CACurrentMediaTime())
        width.constant = 80
        UIView.animate(withDuration: 0.3, animations: { root.layoutIfNeeded() })
        #expect(child.bounds.width == 80)
        #expect((child.layer.animationKeys() ?? []).contains { $0.hasPrefix("bounds") })
    }

    @Test func legacyBeginCommitAnimates() {
        let v = view()
        UIView.beginAnimations("move", context: nil)
        UIView.setAnimationDuration(0.7)
        v.alpha = 0.3
        UIView.commitAnimations()
        #expect(v.layer.animation(forKey: "opacity")?.duration == 0.7)
    }

    // MARK: Property animator

    @Test func propertyAnimatorScrubsAndFinishesAtTheStart() {
        let v = view()
        let animator = UIViewPropertyAnimator(duration: 1, curve: .easeInOut) { v.center.x = 150 }
        #expect(animator.state == .inactive)
        animator.fractionComplete = 0.5
        #expect(animator.state == .active)
        #expect(!animator.isRunning)
        // Scrubbing is linear by default.
        #expect(abs(presentedX(v, CACurrentMediaTime()) - 100) < 1)
        var position: UIViewAnimatingPosition?
        animator.addCompletion { position = $0 }
        animator.stopAnimation(false)
        #expect(animator.state == .stopped)
        animator.finishAnimation(at: .start)
        #expect(position == .start)
        #expect(v.center.x == 50)
        #expect(v.layer.animationKeys() == nil)
        #expect(animator.state == .inactive)
    }

    @Test func propertyAnimatorRunsToTheEnd() {
        let v = view()
        var position: UIViewAnimatingPosition?
        let animator = UIViewPropertyAnimator.runningPropertyAnimator(withDuration: 0.3, delay: 0, options: [.curveLinear],
                                                                      animations: { v.alpha = 0 }, completion: { position = $0 })
        #expect(animator.isRunning)
        advance(0.5)
        #expect(position == .end)
        #expect(v.alpha == 0)
        #expect(v.layer.animationKeys() == nil)
    }

    @Test func propertyAnimatorReversesAndStopsWithoutFinishing() {
        let v = view()
        let animator = UIViewPropertyAnimator(duration: 1, dampingRatio: 1) { v.center.x = 150 }
        animator.pauseAnimation()
        animator.fractionComplete = 0.4
        animator.isReversed = true
        var position: UIViewAnimatingPosition?
        animator.addCompletion { position = $0 }
        animator.continueAnimation(withTimingParameters: UICubicTimingParameters(animationCurve: .linear), durationFactor: 0.5)
        advance(0.6)
        #expect(position == .start)
        #expect(v.center.x == 50)
        let w = view()
        let other = UIViewPropertyAnimator(duration: 1, curve: .linear) { w.center.x = 150 }
        other.fractionComplete = 0.5
        other.stopAnimation(true)
        #expect(other.state == .inactive)
        #expect(abs(w.center.x - 100) < 1)
    }

    @Test func timingParameters() {
        let cubic = UICubicTimingParameters(controlPoint1: CGPoint(x: 0.1, y: 0.2), controlPoint2: CGPoint(x: 0.3, y: 0.4))
        #expect(cubic.timingCurveType == .cubic)
        #expect(cubic.controlPoint2 == CGPoint(x: 0.3, y: 0.4))
        let spring = UISpringTimingParameters(mass: 1, stiffness: 200, damping: 10, initialVelocity: CGVector(dx: 1, dy: 0))
        #expect(spring.timingCurveType == .spring)
        #expect(spring.initialVelocity.dx == 1)
        let animator = UIViewPropertyAnimator(duration: 1, timingParameters: spring)
        #expect(animator.timingParameters?.springTimingParameters === spring)
    }

    // MARK: Visual effects

    @Test func blurEffectSetsTheBackdropAndAnimates() throws {
        let effectView = UIVisualEffectView(effect: nil)
        effectView.frame = CGRect(x: 0, y: 0, width: 100, height: 100)
        _ = effectView.layer._renderNode(at: CACurrentMediaTime())
        UIView.animate(withDuration: 0.5, animations: { effectView.effect = UIBlurEffect(style: .systemMaterial) })
        #expect(effectView.layer._backdropBlurRadius > 0)
        #expect(effectView.layer.animation(forKey: "backdropBlurRadius") != nil)
        let node = try #require(effectView.layer._renderNode(at: CACurrentMediaTime() + 1))
        #expect(node.backdrop != nil)
        let label = UIView()
        effectView.addSubview(label)
        #expect(label.superview === effectView.contentView)
    }

    // MARK: Dynamics

    @Test func gravityAndCollisionsComeToRestOnTheFloor() {
        let reference = UIView(frame: CGRect(x: 0, y: 0, width: 300, height: 400))
        let box = UIView(frame: CGRect(x: 100, y: 0, width: 40, height: 40))
        reference.addSubview(box)
        let animator = UIDynamicAnimator(referenceView: reference)
        let collision = UICollisionBehavior(items: [box])
        collision.translatesReferenceBoundsIntoBoundary = true
        animator.addBehavior(UIGravityBehavior(items: [box]))
        animator.addBehavior(collision)
        for _ in 0..<240 { animator._step(1.0 / 60) }
        #expect(abs(box.center.y - 380) < 2)
        #expect(animator.elapsedTime > 3.9)
        animator.removeAllBehaviors()
    }

    @Test func itemsCollideWithEachOtherAndReportContacts() {
        final class Watcher: NSObject, UICollisionBehaviorDelegate {
            var began = 0
            func collisionBehavior(_ behavior: UICollisionBehavior, beganContactFor item1: any UIDynamicItem, with item2: any UIDynamicItem, at p: CGPoint) {
                began += 1
            }
        }
        let reference = UIView(frame: CGRect(x: 0, y: 0, width: 300, height: 400))
        let a = UIView(frame: CGRect(x: 100, y: 0, width: 40, height: 40))
        let b = UIView(frame: CGRect(x: 100, y: 300, width: 40, height: 40))
        reference.addSubview(a)
        reference.addSubview(b)
        let animator = UIDynamicAnimator(referenceView: reference)
        let collision = UICollisionBehavior(items: [a, b])
        collision.translatesReferenceBoundsIntoBoundary = true
        let watcher = Watcher()
        collision.collisionDelegate = watcher
        animator.addBehavior(UIGravityBehavior(items: [a, b]))
        animator.addBehavior(collision)
        for _ in 0..<300 { animator._step(1.0 / 60) }
        #expect(watcher.began >= 1)
        #expect(a.center.y < b.center.y - 38)
        animator.removeAllBehaviors()
    }

    @Test func snapPushAttachmentAndItemBehaviors() {
        let reference = UIView(frame: CGRect(x: 0, y: 0, width: 300, height: 400))
        let v = UIView(frame: CGRect(x: 0, y: 0, width: 20, height: 20))
        reference.addSubview(v)
        let animator = UIDynamicAnimator(referenceView: reference)
        animator.addBehavior(UISnapBehavior(item: v, snapTo: CGPoint(x: 150, y: 200)))
        for _ in 0..<180 { animator._step(1.0 / 60) }
        #expect(abs(v.center.x - 150) < 1 && abs(v.center.y - 200) < 1)
        animator.removeAllBehaviors()

        let push = UIPushBehavior(items: [v], mode: .instantaneous)
        push.pushDirection = CGVector(dx: 1, dy: 0)
        let props = UIDynamicItemBehavior(items: [v])
        props.resistance = 0
        animator.addBehavior(props)
        animator.addBehavior(push)
        animator._step(1.0 / 60)
        // A 20×20 item has a mass of 0.04: a push of 1 gives it 2500 points/s.
        #expect(abs(props.linearVelocity(for: v).x - 2500) < 1)
        #expect(!push.active)
        animator.removeAllBehaviors()

        let hanging = UIView(frame: CGRect(x: 140, y: 100, width: 20, height: 20))
        reference.addSubview(hanging)
        let rope = UIAttachmentBehavior(item: hanging, attachedToAnchor: CGPoint(x: 150, y: 50))
        #expect(abs(rope.length - 60) < 1e-6)
        animator.addBehavior(rope)
        animator.addBehavior(UIGravityBehavior(items: [hanging]))
        for _ in 0..<120 { animator._step(1.0 / 60) }
        let d = hypot(hanging.center.x - 150, hanging.center.y - 50)
        #expect(abs(d - 60) < 3)
        animator.removeAllBehaviors()
    }

    @Test func fieldsAndRegions() {
        let region = UIRegion(radius: 10).byUnion(with: UIRegion(size: CGSize(width: 100, height: 2)))
        #expect(region.contains(CGPoint(x: 40, y: 0)))
        #expect(!region.contains(CGPoint(x: 40, y: 5)))
        #expect(region.inverse().contains(CGPoint(x: 40, y: 5)))
        let reference = UIView(frame: CGRect(x: 0, y: 0, width: 300, height: 400))
        let v = UIView(frame: CGRect(x: 0, y: 0, width: 20, height: 20))
        reference.addSubview(v)
        let animator = UIDynamicAnimator(referenceView: reference)
        let field = UIFieldBehavior.radialGravityField(position: CGPoint(x: 200, y: 10))
        field.addItem(v)
        animator.addBehavior(field)
        animator._step(0.1)
        #expect(v.center.x > 10)
        animator.removeAllBehaviors()
    }

    /// A plain dynamic item, as apps make to drive a value with dynamics.
    private final class Item: NSObject, UIDynamicItem {
        var center = CGPoint.zero
        var transform = CGAffineTransform.identity
        let bounds: CGRect
        init(size: CGFloat, at center: CGPoint) {
            bounds = CGRect(x: 0, y: 0, width: size, height: size)
            self.center = center
        }
    }

    @Test func aDampedSpringFieldSettlesOnItsPositionAsOnIOS() {
        let item = Item(size: 50, at: .zero)
        let animator = UIDynamicAnimator()
        let props = UIDynamicItemBehavior(items: [item])
        props.density = 0.1
        props.resistance = 12.8
        props.allowsRotation = false
        let field = UIFieldBehavior.springField()
        field.position = CGPoint(x: 100, y: 100)
        field.strength = 2.56
        field.addItem(item)
        var frames: [(x: CGFloat, vx: CGFloat)] = []
        props.action = { frames.append((item.center.x, props.linearVelocity(for: item).x)) }
        animator.addBehavior(props)
        animator.addBehavior(field)
        advance(2)
        // The iOS simulator's frames: positions and velocities after each of the first five.
        let ios: [(CGFloat, CGFloat)] = [(0.6426, 77.1084), (3.5938, 207.8620), (8.3581, 309.5482), (14.4864, 385.0169), (21.5787, 437.2354)]
        #expect(frames.count >= 119)
        for (i, expected) in ios.enumerated() where i < frames.count {
            #expect(abs(frames[i].x - expected.0) < 0.01, "frame \(i + 1): x \(frames[i].x)")
            #expect(abs(frames[i].vx - expected.1) < 0.01, "frame \(i + 1): vx \(frames[i].vx)")
        }
        // At 0.5 s it has overshot to 105.54 on iOS; after 2 s it's at rest on the field's position.
        if frames.count > 30 { #expect(abs(frames[30].x - 105.5423) < 0.01) }
        #expect(abs(item.center.x - 100) < 0.01 && abs(item.center.y - 100) < 0.01)
        animator.removeAllBehaviors()
    }

    @Test func aFrameAHairOverASixtiethStillTakesTwoSubsteps() {
        // Frame times come from subtracting timestamps, so a 1/60 s frame is often 1/60 plus rounding noise. It
        // must step like an exact 1/60 s frame (two 1/120 s substeps), not three shorter ones.
        func velocity(after dt: TimeInterval) -> CGFloat {
            let item = Item(size: 50, at: .zero)
            let animator = UIDynamicAnimator()
            let props = UIDynamicItemBehavior(items: [item])
            props.density = 0.1
            props.resistance = 12.8
            let field = UIFieldBehavior.springField()
            field.position = CGPoint(x: 100, y: 100)
            field.strength = 2.56
            field.addItem(item)
            animator.addBehavior(props)
            animator.addBehavior(field)
            animator._step(dt)
            defer { animator.removeAllBehaviors() }
            return props.linearVelocity(for: item).x
        }
        let exact = velocity(after: 1.0 / 60)
        let start: CFTimeInterval = 54_321.123
        let noisy = (start + 1.0 / 60) - start
        #expect(noisy > 1.0 / 60)
        #expect(abs(velocity(after: noisy) - exact) < 1e-6)
        #expect(abs(velocity(after: 1.0 / 60 * (1 + 1e-9)) - exact) < 1e-6)
    }

    @Test func fieldForceLawsMatchIOS() {
        // iOS's defaults.
        #expect(UIFieldBehavior.springField().falloff == -1)
        #expect(UIFieldBehavior.radialGravityField(position: .zero).falloff == 2)
        #expect(UIFieldBehavior.electricField().falloff == 1 && UIFieldBehavior.magneticField().falloff == 1)
        #expect(UIFieldBehavior.dragField().falloff == 0 && UIFieldBehavior.vortexField().falloff == 0)
        #expect(UIFieldBehavior.linearGravityField(direction: CGVector(dx: 0, dy: 1)).falloff == 0)
        #expect(UIFieldBehavior.springField().minimumRadius == 0.0030517578125)

        /// The velocity of a 50-point item 100 points left of the field after the first frame (a 1/120 s step).
        func firstVelocity(_ field: UIFieldBehavior, density: CGFloat = 1, charge: CGFloat = 0, resistance: CGFloat = 0,
                           start: CGPoint = .zero, gravity: Bool = false) -> CGPoint {
            let item = Item(size: 50, at: CGPoint(x: 0, y: 100))
            let animator = UIDynamicAnimator()
            field.position = CGPoint(x: 100, y: 100)
            field.addItem(item)
            let props = UIDynamicItemBehavior(items: [item])
            props.density = density
            props.charge = charge
            props.resistance = resistance
            props.allowsRotation = false
            var first: CGPoint?
            props.action = { if first == nil { first = props.linearVelocity(for: item) } }
            animator.addBehavior(props)
            animator.addBehavior(field)
            if gravity { animator.addBehavior(UIGravityBehavior(items: [item])) }
            if start != .zero { props.addLinearVelocity(start, for: item) }
            advance(0.02)
            animator.removeAllBehaviors()
            return first ?? CGPoint(x: CGFloat.nan, y: CGFloat.nan)
        }
        func close(_ a: CGPoint, _ x: CGFloat, _ y: CGFloat) -> Bool { abs(a.x - x) < 0.001 && abs(a.y - y) < 0.001 }
        // Measured in the iOS simulator.
        #expect(close(firstVelocity(.springField()), 3.3333, 0))
        #expect(close(firstVelocity(.radialGravityField(position: .zero)), 0.8333, 0))
        #expect(close(firstVelocity(.radialGravityField(position: .zero), density: 0.1), 0.8333, 0))
        #expect(close(firstVelocity(.linearGravityField(direction: CGVector(dx: 0, dy: 1))), 0, 0.8333))
        #expect(close(firstVelocity(.dragField(), start: CGPoint(x: 100, y: 0)), 96.6667, 0))
        #expect(close(firstVelocity(.dragField(), density: 0.1, start: CGPoint(x: 100, y: 0)), 66.6667, 0))
        #expect(close(firstVelocity(.velocityField(direction: CGVector(dx: 0, dy: 100))), 0, 10000))
        #expect(close(firstVelocity(.vortexField()), 0, -13.3333))
        #expect(close(firstVelocity(.vortexField(), density: 0.1), 0, -1333.3333))
        #expect(close(firstVelocity(.electricField(), charge: 1), -3.3333, 0))
        #expect(close(firstVelocity(.magneticField(), charge: 1, start: CGPoint(x: 0, y: 100)), 3.3333, 100))
        let still = UIFieldBehavior.linearGravityField(direction: CGVector(dx: 0, dy: 0))
        #expect(close(firstVelocity(still, resistance: 4, start: CGPoint(x: 100, y: 0)), 96.7742, 0))
        #expect(close(firstVelocity(UIFieldBehavior.linearGravityField(direction: CGVector(dx: 0, dy: 0)), gravity: true), 0, 8.3333))
        let far = UIFieldBehavior.springField()
        far.minimumRadius = 200
        #expect(close(firstVelocity(far), 6.6667, 0))
        let outside = UIFieldBehavior.springField()
        outside.region = UIRegion(radius: 99)
        #expect(close(firstVelocity(outside), 0, 0))
    }

    @Test func updateLinkFiresWhileEnabled() {
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 100, height: 100))
        window.isHidden = false
        let v = UIView()
        window.addSubview(v)
        var times: [TimeInterval] = []
        let link = UIUpdateLink(view: v) { _, info in times.append(info.modelTime) }
        advance(0.1)
        #expect(times.isEmpty)
        link.isEnabled = true
        advance(0.1)
        #expect(times.count >= 5)
        link.isEnabled = false
        window.isHidden = true
    }

    /// A button sets its title on every layout; the same text again mustn't relayout it, or every frame
    /// would lay out and redraw (and the app never idles).
    @Test func idleButtonsSettle() {
        let root = UIView(frame: CGRect(x: 0, y: 0, width: 200, height: 100))
        let button = UIButton(type: .system)
        button.setTitle("Go", for: .normal)
        button.frame = CGRect(x: 10, y: 10, width: 100, height: 40)
        root.addSubview(button)
        for _ in 0..<3 {
            root.layer.layoutIfNeeded()
            CATransaction.flush()
            CALayer._clearDirty()
            _ = root.layer._renderNode(at: CACurrentMediaTime())
        }
        root.layer.layoutIfNeeded()
        CATransaction.flush()
        #expect(!CALayer.isDirty)
        #expect(!button.layer.needsLayout())
    }

    @Test func keyframesEaseInAndOutByDefault() {
        let v = view()
        let start = CACurrentMediaTime()
        UIView.animateKeyframes(withDuration: 1, delay: 0, options: [], animations: {
            UIView.addKeyframe(withRelativeStartTime: 0, relativeDuration: 1) { v.center.x = 150 }
        })
        let k = v.layer.animation(forKey: "keyframes.position") as? CAKeyframeAnimation
        #expect(abs((k?.timingFunction?.c1.x ?? 0) - 0.42) < 1e-6)
        // A quarter of the way in, an ease-in-out curve has covered well under a quarter of the distance.
        #expect(presentedX(v, start + 0.25) < 70)
    }

    @Test func zeroDurationChangesAtOnce() async {
        let v = view()
        var finished: Bool?
        UIView.animate(withDuration: 0, delay: 0.5, options: [], animations: { v.alpha = 0.3; v.center.x = 120 },
                       completion: { finished = $0 })
        #expect(v.layer.animationKeys() == nil)
        #expect(abs(v.alpha - 0.3) < 1e-6)
        UIView.animate(withDuration: 0, delay: 0, usingSpringWithDamping: 0.5, initialSpringVelocity: 0, options: [],
                       animations: { v.center.x = 20 })
        UIView.animateKeyframes(withDuration: 0, delay: 0, options: [], animations: {
            UIView.addKeyframe(withRelativeStartTime: 0, relativeDuration: 1) { v.alpha = 1 }
        })
        UIView.transition(with: v, duration: 0, options: [.transitionFlipFromLeft], animations: { v.backgroundColor = .red })
        #expect(v.layer.animationKeys() == nil)
        #expect(v.center.x == 20 && v.alpha == 1)
        // The completion still comes asynchronously.
        #expect(finished == nil)
        for _ in 0..<5 where finished == nil { await Task.yield(); try? await Task.sleep(nanoseconds: 10_000_000) }
        #expect(finished == true)
    }

    @Test func pausedAnimatorNeedsNoFrames() {
        let v = view()
        let animator = UIViewPropertyAnimator(duration: 1, curve: .linear) { v.center.x = 150 }
        animator.startAnimation()
        #expect(animator._link != nil)
        animator.pauseAnimation()
        #expect(animator._link == nil)
        animator.fractionComplete = 0.5
        #expect(abs(presentedX(v, CACurrentMediaTime()) - 100) < 1)
        // Its animations, held at a fraction, don't ask for frames by themselves.
        // (Only this view's layer, whatever other tests left running.)
        let others = CALayer.animatingLayers.filter { $0.key != ObjectIdentifier(v.layer) }
        CALayer.animatingLayers = CALayer.animatingLayers.filter { $0.key == ObjectIdentifier(v.layer) }
        CALayer._advanceAnimations(to: CACurrentMediaTime())
        CALayer._clearDirty()
        CALayer._advanceAnimations(to: CACurrentMediaTime() + 0.1)
        #expect(!CALayer.isDirty)
        CALayer.animatingLayers.merge(others) { a, _ in a }
        animator.startAnimation()
        #expect(animator._link != nil)
        animator.stopAnimation(true)
        #expect(animator._link == nil)
    }

    @Test func repeatingAnimationsDontKeepTheirViewAlive() {
        weak var weakView: UIView?
        do {
            let v = view()
            weakView = v
            UIView.animate(withDuration: 1, delay: 0, options: [.repeat, .autoreverse], animations: { v.alpha = 0.2 })
            #expect(v._isInteractionBlockedByAnimation)
        }
        #expect(weakView == nil)
        advance(0.05)
    }

    @Test func glassAndColorEffects() {
        let glass = UIGlassEffect(style: .regular)
        glass.tintColor = .systemBlue
        glass.isInteractive = true
        let effectView = UIVisualEffectView(effect: glass)
        #expect(effectView.layer._backdropBlurRadius > 0)
        #expect(glass.isInteractive)
        effectView.effect = UIColorEffect(color: .red)
        #expect(effectView.layer._backdropBlurRadius == 0)
        let container = UIGlassContainerEffect()
        container.spacing = 12
        effectView.effect = container
        #expect(container.spacing == 12)
    }

    @Test func tiltedBoxesTipOverAndLieFlat() {
        let reference = UIView(frame: CGRect(x: 0, y: 0, width: 300, height: 400))
        let box = UIView(frame: CGRect(x: 100, y: 200, width: 60, height: 60))
        box.transform = CGAffineTransform(rotationAngle: .pi / 4 + 0.2)
        let other = UIView(frame: CGRect(x: 200, y: 100, width: 40, height: 40))
        other.transform = CGAffineTransform(rotationAngle: 0.5)
        reference.addSubview(box)
        reference.addSubview(other)
        let animator = UIDynamicAnimator(referenceView: reference)
        let collision = UICollisionBehavior(items: [box, other])
        collision.translatesReferenceBoundsIntoBoundary = true
        animator.addBehavior(UIGravityBehavior(items: [box, other]))
        animator.addBehavior(collision)
        for _ in 0..<600 { animator._step(1.0 / 60) }
        for v in [box, other] {
            let angle = atan2(v.transform.b, v.transform.a)
            // Off a right angle by a few degrees at most: on its side, not on a corner.
            let off = abs(angle - (angle / (.pi / 2)).rounded() * (.pi / 2))
            #expect(off < 0.08, "angle \(angle)")
            #expect(abs(v.center.y - (400 - v.bounds.height / 2)) < 3, "y \(v.center.y)")
        }
        let running = animator.isRunning
        let motion = [box, other].map { (animator._body($0).velocity, animator._body($0).angularVelocity) }
        #expect(running == false, "\(motion)")
        animator.removeAllBehaviors()
    }

    @Test func performWithoutAnimationTurnsNestedBlocksOff() {
        let v = view()
        #expect(UIView.areAnimationsEnabled)
        UIView.performWithoutAnimation {
            #expect(!UIView.areAnimationsEnabled)
            UIView.animate(withDuration: 1) { v.alpha = 0.4 }
        }
        #expect(UIView.areAnimationsEnabled)
        #expect(v.layer.animationKeys() == nil)
        #expect(abs(v.alpha - 0.4) < 1e-6)
    }

    @Test func abandonedPausedAnimatorGoesAwayWithItsAnimations() {
        let v = view()
        weak var weakAnimator: UIViewPropertyAnimator?
        do {
            let animator = UIViewPropertyAnimator(duration: 1, curve: .linear) { v.center.x = 150 }
            weakAnimator = animator
            animator.pauseAnimation()
            animator.fractionComplete = 0.25
            #expect(v.layer.animationKeys() != nil)
        }
        #expect(weakAnimator == nil)
        #expect(v.layer.animationKeys() == nil)
        #expect(v.center.x == 150)
        advance(0.05)
    }

    @Test func runningAnimatorStaysAliveUntilItEnds() {
        let v = view()
        weak var weakAnimator: UIViewPropertyAnimator?
        var position: UIViewAnimatingPosition?
        do {
            let animator = UIViewPropertyAnimator(duration: 0.2, curve: .linear) { v.alpha = 0 }
            animator.addCompletion { position = $0 }
            animator.startAnimation()
            weakAnimator = animator
        }
        #expect(weakAnimator != nil)
        advance(0.4)
        #expect(position == .end)
        #expect(weakAnimator == nil)
    }

    @Test func fastItemsStayInsideTheReferenceBounds() {
        let reference = UIView(frame: CGRect(x: 0, y: 0, width: 300, height: 400))
        let dot = UIView(frame: CGRect(x: 140, y: 300, width: 10, height: 10))
        reference.addSubview(dot)
        let animator = UIDynamicAnimator(referenceView: reference)
        let collision = UICollisionBehavior(items: [dot])
        collision.translatesReferenceBoundsIntoBoundary = true
        let item = UIDynamicItemBehavior(items: [dot])
        animator.addBehavior(collision)
        animator.addBehavior(item)
        // 6000 points a second: 50 points a substep, well past the floor in one go.
        item.addLinearVelocity(CGPoint(x: 0, y: 6000), for: dot)
        for _ in 0..<120 { animator._step(1.0 / 60) }
        #expect(dot.center.y <= 396 && dot.center.y >= 0, "y \(dot.center.y)")
        animator.removeAllBehaviors()
    }

    @Test func removedItemsAreLetGo() {
        let reference = UIView(frame: CGRect(x: 0, y: 0, width: 300, height: 400))
        let animator = UIDynamicAnimator(referenceView: reference)
        let gravity = UIGravityBehavior(items: [])
        animator.addBehavior(gravity)
        weak var weakItem: UIView?
        do {
            let item = UIView(frame: CGRect(x: 0, y: 0, width: 20, height: 20))
            weakItem = item
            gravity.addItem(item)
            animator._step(1.0 / 60)
            gravity.removeItem(item)
        }
        #expect(weakItem == nil)
        animator.removeAllBehaviors()
    }
}
}
