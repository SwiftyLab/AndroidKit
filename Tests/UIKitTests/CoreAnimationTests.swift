import Foundation
import Testing
@testable import QuartzCore
@testable import Compositor
@testable import UIKit

extension SharedStateTests {
/// QuartzCore's animation model: timing, springs, keyframes, groups, transforms, transactions and
/// implicit actions, and the shape, gradient and replicator layers.
@MainActor @Suite(.serialized) struct CoreAnimationTests {
    private let t0 = CACurrentMediaTime() + 1000

    private func layer() -> CALayer {
        let l = CALayer()
        l.bounds = CGRect(x: 0, y: 0, width: 10, height: 10)
        return l
    }

    private func x(_ l: CALayer, _ time: CFTimeInterval) -> CGFloat {
        (l._presented("position", time) as? CGPoint)?.x ?? l.position.x
    }

    private func move(_ from: CGFloat, _ to: CGFloat) -> CABasicAnimation {
        let a = CABasicAnimation(keyPath: "position.x")
        a.fromValue = from
        a.toValue = to
        a.duration = 1
        a.beginTime = t0
        a.timingFunction = CAMediaTimingFunction(name: .linear)
        return a
    }

    @Test func timingFunctions() {
        #expect(CAMediaTimingFunction(name: .linear).evaluate(0.3) == 0.3)
        #expect(abs(CAMediaTimingFunction(name: .easeInEaseOut).evaluate(0.5) - 0.5) < 1e-4)
        #expect(CAMediaTimingFunction(name: .easeIn).evaluate(0.25) < 0.25)
        #expect(CAMediaTimingFunction(name: .easeOut).evaluate(0.25) > 0.25)
    }

    @Test func springSolverSettlesAndOvershoots() {
        let bouncy = _SpringSolver(mass: 1, stiffness: 100, damping: 5, initialVelocity: 0)
        #expect(bouncy.progress(0) == 0)
        #expect((0..<200).map { bouncy.progress(Double($0) / 100) }.max()! > 1.1)
        #expect(abs(bouncy.progress(bouncy.settlingDuration + 0.1) - 1) < 0.002)
        let critical = _SpringSolver(mass: 1, stiffness: 100, damping: 20, initialVelocity: 0)
        #expect((0..<300).allSatisfy { critical.progress(Double($0) / 100) <= 1.0001 })
        // Fitted to a duration: it settles around then.
        let fitted = _SpringSolver.fitting(duration: 0.5, dampingRatio: 0.7, initialVelocity: 0)
        #expect(abs(fitted.settlingDuration - 0.5) < 0.05)
        let spring = CASpringAnimation(perceptualDuration: 0.4, bounce: 0.3)
        #expect(abs(spring.perceptualDuration - 0.4) < 1e-6)
        #expect(abs(spring.bounce - 0.3) < 1e-6)
    }

    @Test func basicAnimationTimingAndFill() {
        let l = layer()
        l.add(move(0, 100), forKey: "m")
        #expect(abs(x(l, t0 + 0.5) - 50) < 1e-6)
        // Before it starts and after it ends (fill mode removed): the model value.
        #expect(x(l, t0 - 0.1) == 0)
        #expect(x(l, t0 + 1.5) == 0)
        let kept = move(0, 100)
        kept.fillMode = .forwards
        kept.isRemovedOnCompletion = false
        let k = layer()
        k.add(kept, forKey: "m")
        #expect(x(k, t0 + 5) == 100)
        let early = move(0, 100)
        early.fillMode = .backwards
        let e = layer()
        e.add(early, forKey: "m")
        #expect(x(e, t0 - 1) == 0)
    }

    @Test func repeatAutoreverseAndSpeed() {
        let a = move(0, 100)
        a.repeatCount = 2
        a.autoreverses = true
        let l = layer()
        l.add(a, forKey: "m")
        #expect(abs(x(l, t0 + 1.25) - 75) < 1e-6)
        #expect(abs(x(l, t0 + 2.25) - 25) < 1e-6)
        let fast = move(0, 100)
        fast.speed = 2
        let f = layer()
        f.add(fast, forKey: "m")
        #expect(abs(x(f, t0 + 0.25) - 50) < 1e-6)
        let offset = move(0, 100)
        offset.timeOffset = 0.5
        let o = layer()
        o.add(offset, forKey: "m")
        #expect(abs(x(o, t0) - 50) < 1e-6)
    }

    @Test func keyframesLinearAndDiscrete() {
        let k = CAKeyframeAnimation(keyPath: "position.x")
        k.values = [0, 100, 50]
        k.keyTimes = [0, 0.5, 1]
        k.duration = 1
        k.beginTime = t0
        let l = layer()
        l.add(k, forKey: "k")
        #expect(abs(x(l, t0 + 0.25) - 50) < 1e-6)
        #expect(abs(x(l, t0 + 0.75) - 75) < 1e-6)
        let d = CAKeyframeAnimation(keyPath: "position.x")
        d.values = [0, 100, 50]
        d.calculationMode = .discrete
        d.duration = 1
        d.beginTime = t0
        let m = layer()
        m.add(d, forKey: "k")
        #expect(x(m, t0 + 0.4) == 100)
        #expect(x(m, t0 + 0.1) == 0)
    }

    @Test func keyframesAlongAPath() {
        let path = CGMutablePath()
        path.move(to: CGPoint(x: 0, y: 0))
        path.addLine(to: CGPoint(x: 100, y: 0))
        let k = CAKeyframeAnimation(keyPath: "position")
        k.path = path
        k.duration = 1
        k.beginTime = t0
        let l = layer()
        l.add(k, forKey: "k")
        let p = l._presented("position", t0 + 0.5) as? CGPoint
        #expect(abs((p?.x ?? 0) - 50) < 1e-3)
    }

    @Test func groupsTimeTheirChildren() {
        let g = CAAnimationGroup()
        let child = move(0, 100)
        child.beginTime = 0.5
        g.animations = [child]
        g.duration = 2
        g.beginTime = t0
        let l = layer()
        l.add(g, forKey: "g")
        #expect(x(l, t0 + 0.25) == 0)
        #expect(abs(x(l, t0 + 1) - 50) < 1e-6)
    }

    @Test func additiveAnimationsStack() {
        let l = layer()
        l.position = CGPoint(x: 10, y: 0)
        let a = move(0, 100)
        a.isAdditive = true
        l.add(a, forKey: "a")
        #expect(abs(x(l, t0 + 0.5) - 60) < 1e-6)
    }

    @Test func additiveBoundsShrinkFromANegativeSizeDelta() {
        // What UIView.animate adds when a view grows from 100 to 300 wide: the old size minus the new.
        let l = layer()
        l.bounds = CGRect(x: 0, y: 0, width: 300, height: 40)
        let a = CABasicAnimation(keyPath: "bounds")
        a.fromValue = CGRect(origin: .zero, size: CGSize(width: -200, height: 0))
        a.toValue = CGRect.zero
        a.isAdditive = true
        a.duration = 1
        a.beginTime = t0
        a.timingFunction = CAMediaTimingFunction(name: .linear)
        l.add(a, forKey: "grow")
        let halfway = l._presented("bounds", t0 + 0.5) as? CGRect
        #expect(halfway?.origin.x == 0 && halfway?.size.width == 200)
    }

    @Test func transformsInterpolateByRotation() {
        let l = layer()
        let a = CABasicAnimation(keyPath: "transform")
        a.fromValue = CATransform3DIdentity
        a.toValue = CATransform3DMakeRotation(.pi / 2, 0, 0, 1)
        a.duration = 1
        a.beginTime = t0
        a.timingFunction = CAMediaTimingFunction(name: .linear)
        l.add(a, forKey: "t")
        let mid = l._presented("transform", t0 + 0.5) as? CATransform3D
        let expected = CATransform3DMakeRotation(.pi / 4, 0, 0, 1)
        #expect(abs((mid?.m11 ?? 0) - expected.m11) < 1e-6)
        #expect(abs((mid?.m12 ?? 0) - expected.m12) < 1e-6)
        // Key paths into the transform: rotation.z by value.
        let r = CABasicAnimation(keyPath: "transform.rotation.z")
        r.fromValue = 0
        r.toValue = CGFloat.pi
        r.duration = 1
        r.beginTime = t0
        r.timingFunction = CAMediaTimingFunction(name: .linear)
        let m = layer()
        m.add(r, forKey: "r")
        let half = m._presented("transform", t0 + 0.5) as? CATransform3D
        #expect(abs(half?.m11 ?? 1) < 1e-6)
        #expect(abs((half?.m12 ?? 0) - 1) < 1e-6)
    }

    @Test func transactionCompletionWaitsForAnimations() {
        var done = false
        let l = layer()
        CATransaction.begin()
        CATransaction.setCompletionBlock { done = true }
        l.add(move(0, 100), forKey: "m")
        CATransaction.commit()
        CALayer._advanceAnimations(to: t0 + 0.5)
        CATransaction._runCompletions()
        #expect(!done)
        CALayer._advanceAnimations(to: t0 + 2)
        CATransaction._runCompletions()
        #expect(done)
    }

    @Test func delegateHearsStartAndStop() {
        final class Watcher: NSObject, CAAnimationDelegate {
            var started = 0, stopped: [Bool] = []
            func animationDidStart(_ anim: CAAnimation) { started += 1 }
            func animationDidStop(_ anim: CAAnimation, finished flag: Bool) { stopped.append(flag) }
        }
        let watcher = Watcher()
        let a = move(0, 100)
        a.delegate = watcher
        let l = layer()
        l.add(a, forKey: "m")
        CALayer._advanceAnimations(to: t0 + 0.1)
        #expect(watcher.started == 1)
        l.removeAnimation(forKey: "m")
        CALayer._advanceAnimations(to: t0 + 0.2)
        #expect(watcher.stopped == [false])
    }

    @Test func implicitActionsAfterTheFirstCommit() {
        let l = layer()
        l.opacity = 0.5
        #expect(l.animation(forKey: "opacity") == nil)
        _ = l._renderNode(at: CACurrentMediaTime())
        l.opacity = 0.2
        let a = l.animation(forKey: "opacity") as? CABasicAnimation
        #expect(a != nil)
        #expect(a?.duration == 0.25)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        l.cornerRadius = 4
        CATransaction.commit()
        #expect(l.animation(forKey: "cornerRadius") == nil)
        l.actions = ["borderWidth": NSNull()]
        l.borderWidth = 2
        #expect(l.animation(forKey: "borderWidth") == nil)
        // Layers backing views don't animate outside animation blocks.
        let view = UIView(frame: CGRect(x: 0, y: 0, width: 10, height: 10))
        _ = view.layer._renderNode(at: CACurrentMediaTime())
        view.alpha = 0.3
        #expect(view.layer.animationKeys() == nil)
    }

    @Test func presentationAndModel() {
        let l = layer()
        l.add(move(0, 100), forKey: "m")
        #expect(l.model() === l)
        let p = l.presentation()
        #expect(p != nil)
        #expect(p?.model() === l)
    }

    @Test func shapeLayerTrimsItsStroke() throws {
        let path = CGMutablePath()
        path.move(to: .zero)
        path.addLine(to: CGPoint(x: 100, y: 0))
        let half = CAShapeLayer._trim(path, from: 0.25, to: 0.75)
        let points = half.elements.compactMap { e -> CGPoint? in
            switch e {
            case .moveToPoint(let p), .addLineToPoint(let p): return p
            default: return nil
            }
        }
        #expect(abs((points.first?.x ?? 0) - 25) < 1e-3)
        #expect(abs((points.last?.x ?? 0) - 75) < 1e-3)
        let shape = CAShapeLayer()
        shape.bounds = CGRect(x: 0, y: 0, width: 100, height: 20)
        shape.path = CGPath(rect: CGRect(x: 10, y: 5, width: 80, height: 10), transform: nil)
        shape.fillColor = UIColor.red.cgColor
        let node = try #require(shape._renderNode(at: CACurrentMediaTime()))
        #expect(node.contents != nil)
        // strokeEnd animates.
        _ = shape._renderNode(at: CACurrentMediaTime())
        shape.strokeEnd = 0.5
        #expect(shape.animation(forKey: "strokeEnd") != nil)
    }

    @Test func gradientLayersDrawEveryType() throws {
        for type in [CAGradientLayerType.axial, .radial, .conic] {
            let g = CAGradientLayer()
            g.bounds = CGRect(x: 0, y: 0, width: 40, height: 40)
            g.type = type
            g.colors = [UIColor.red.cgColor, UIColor.blue.cgColor]
            let node = try #require(g._renderNode(at: CACurrentMediaTime()))
            #expect(node.contents != nil)
        }
    }

    /// A shape layer that masks clips to its path, though its own bounds are empty, as on iOS: a zero-size layer
    /// whose sublayers draw a bar, masked by a rounded rect path, shows the bar inside the path.
    @Test func aShapeMaskClipsToItsPathOutsideItsBounds() throws {
        let holder = CALayer()
        let bar = CAShapeLayer()
        bar.path = CGPath(rect: CGRect(x: 10, y: 10, width: 50, height: 8), transform: nil)
        bar.fillColor = UIColor.red.cgColor
        holder.addSublayer(bar)
        let mask = CAShapeLayer()
        mask.path = UIBezierPath(roundedRect: CGRect(x: 10, y: 10, width: 80, height: 8), cornerRadius: 4).cgPath
        holder.mask = mask
        let node = try #require(holder._renderNode(at: CACurrentMediaTime()))
        #expect(!node.masksToBounds)
        let clipper = try #require(node.children.first)
        #expect(clipper.masksToBounds && clipper.bounds == SIMD4(10, 10, 80, 8) && clipper.cornerRadius == 4)
        // The bar is inside the clip.
        #expect(clipper.children.count == 2)
        // A larger square keeps its corner radius, not half its side.
        mask.path = UIBezierPath(roundedRect: CGRect(x: 0, y: 0, width: 50, height: 50), cornerRadius: 6).cgPath
        let square = try #require(holder._renderNode(at: CACurrentMediaTime())?.children.first)
        #expect(square.cornerRadius == 6)
    }

    @Test func aShapeMaskCutsTheGradientToItsOutline() throws {
        let g = CAGradientLayer()
        g.bounds = CGRect(x: 0, y: 0, width: 40, height: 40)
        g.contentsScale = 1
        g.colors = [UIColor.red.cgColor, UIColor.blue.cgColor]
        let ring = CAShapeLayer()
        ring.frame = g.bounds
        ring.path = CGPath(ellipseIn: CGRect(x: 5, y: 5, width: 30, height: 30), transform: nil)
        ring.fillColor = nil
        ring.strokeColor = UIColor.black.cgColor
        ring.lineWidth = 4
        g.mask = ring
        let bitmap = try #require(g._renderNode(at: CACurrentMediaTime())?.contents?.texture.bitmap)
        func alpha(_ x: Int, _ y: Int) -> UInt8 { bitmap.pixels[(y * bitmap.width + x) * 4 + 3] }
        // On the ring the gradient shows; in its middle and in the corners it doesn't.
        #expect(alpha(20, 5) > 200)
        #expect(alpha(20, 20) == 0)
        #expect(alpha(1, 1) == 0)
        // A stroke trimmed to its first half leaves the other half out (points a quarter turn from its ends).
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        ring.strokeEnd = 0.5
        CATransaction.commit()
        let trimmed = try #require(g._renderNode(at: CACurrentMediaTime())?.contents?.texture.bitmap)
        let onRing = [(30, 30), (9, 30), (9, 9), (30, 9)].map { trimmed.pixels[($0.1 * trimmed.width + $0.0) * 4 + 3] }
        #expect(onRing.filter { $0 > 200 }.count == 2)
    }

    @Test func replicatorMakesInstances() throws {
        let r = CAReplicatorLayer()
        r.bounds = CGRect(x: 0, y: 0, width: 100, height: 100)
        r.instanceCount = 4
        r.instanceTransform = CATransform3DMakeTranslation(10, 0, 0)
        let dot = CALayer()
        dot.bounds = CGRect(x: 0, y: 0, width: 5, height: 5)
        dot.backgroundColor = UIColor.red.cgColor
        r.addSublayer(dot)
        let node = try #require(r._renderNode(at: CACurrentMediaTime()))
        #expect(node.children.count >= 4)
    }

    @Test func displayLinkHonorsItsFrameRate() {
        var fired = 0
        let link = CADisplayLink { _ in fired += 1 }
        link.preferredFrameRateRange = CAFrameRateRange(minimum: 30, maximum: 30, preferred: 30)
        link.add(to: .main, forMode: .common)
        defer { link.invalidate() }
        for i in 0..<60 { CADisplayLink._tick(timestamp: t0 + Double(i) / 60, duration: 1.0 / 60) }
        #expect(fired >= 29 && fired <= 31)
    }

    /// A frame drawn because Android asked for the window's redraw is timed by the clock, later than a vsync that
    /// is still to be handled: the link mustn't see that vsync's earlier time after it.
    @Test func displayLinkTimeNeverGoesBack() {
        var times: [CFTimeInterval] = []
        let link = CADisplayLink { times.append($0.timestamp) }
        link.add(to: .main, forMode: .common)
        defer { link.invalidate() }
        for t in [t0, t0 + 0.020, t0 + 0.017, t0 + 0.020, t0 + 0.034] { CADisplayLink._tick(timestamp: t, duration: 1.0 / 60) }
        #expect(times == [t0, t0 + 0.020, t0 + 0.034])
    }

    @Test func layerBackdropReachesTheRenderTree() throws {
        let l = layer()
        l._backdropBlurRadius = 10
        l._backdropSaturation = 1.8
        let node = try #require(l._renderNode(at: CACurrentMediaTime()))
        #expect(node.backdrop?.radius == 10)
    }

    @Test func layerSpeedAndTimeOffsetPauseAndResume() {
        let parent = layer(), l = layer()
        parent.addSublayer(l)
        let now = CACurrentMediaTime()
        let a = move(0, 100)
        a.beginTime = now
        l.add(a, forKey: "move")
        // Pausing the superlayer, the usual way: speed 0 and the time it stopped at.
        let paused = parent.convertTime(now + 0.25, from: nil)
        parent.speed = 0
        parent.timeOffset = paused
        #expect(abs(l.convertTime(now + 5, from: nil) - (now + 0.25)) < 1e-9)
        // The sublayer renders where its animation was at the pause, however late the frame.
        let node = l._renderNode(at: parent._timeFromParent(now + 5))
        #expect(abs((node?.transform.m[12] ?? 0) - 20) < 0.5)
        // Resuming: the clock picks up where it stopped.
        parent.speed = 1
        parent.timeOffset = 0
        parent.beginTime = 0
        parent.beginTime = parent.convertTime(now + 5, from: nil) - paused
        #expect(abs(l.convertTime(now + 5.5, from: nil) - (now + 0.75)) < 1e-9)
        #expect(abs(l.convertTime(l.convertTime(now + 7, from: nil), to: nil) - (now + 7)) < 1e-9)
        l.removeAllAnimations()
    }

    @Test func shapePathsOnlyAnimateExplicitly() {
        let shape = CAShapeLayer()
        shape.frame = CGRect(x: 0, y: 0, width: 50, height: 50)
        shape.path = CGPath(rect: CGRect(x: 0, y: 0, width: 10, height: 10), transform: nil)
        _ = shape._renderNode(at: CACurrentMediaTime())
        // A new path (set in a layout pass, say) shows at once, as on iOS; the stroke's end animates.
        shape.path = CGPath(rect: CGRect(x: 0, y: 0, width: 40, height: 40), transform: nil)
        #expect(shape.animation(forKey: "path") == nil)
        shape.lineDashPattern = [2, 2]
        #expect(shape.animation(forKey: "lineDashPattern") == nil)
        shape.strokeEnd = 0.5
        #expect(shape.animation(forKey: "strokeEnd") != nil)
        let morph = CABasicAnimation(keyPath: "path")
        morph.fromValue = CGPath(rect: CGRect(x: 0, y: 0, width: 10, height: 10), transform: nil)
        morph.duration = 1
        shape.add(morph, forKey: "morph")
        let mid = shape._presentedShape(at: (shape.animation(forKey: "morph")?.beginTime ?? 0) + 0.5).path
        #expect(abs((mid?.boundingBox.width ?? 0) - 25) < 0.5)
        shape.removeAllAnimations()
        CALayer._advanceAnimations(to: CACurrentMediaTime())
    }

    @Test func aLayerAskedToDisplayWhileItDrawsIsNotLeftNeedingDisplay() {
        // A layer whose drawing asks for another display (as a view that changes its own text or colors while
        // drawing does): as on iOS the request is ignored, so the display pass ends instead of starting over.
        final class SelfInvalidating: CALayer, @unchecked Sendable {
            var draws = 0
            override func draw(in ctx: CGContext) {
                draws += 1
                setNeedsDisplay()
            }
        }
        let l = SelfInvalidating()
        l.bounds = CGRect(x: 0, y: 0, width: 10, height: 10)
        l.setNeedsDisplay()
        l.displayIfNeeded()
        #expect(l.draws == 1)
        #expect(!l.needsDisplay())
        l.displayIfNeeded()
        #expect(l.draws == 1)
        // Asked after the drawing, it displays again.
        l.setNeedsDisplay()
        #expect(l.needsDisplay())
        l.displayIfNeeded()
        #expect(l.draws == 2)
    }
}
}
