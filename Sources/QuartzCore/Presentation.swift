import Compositor
import CoreGraphics
import Foundation
import UIKitFoundationShims
import Rasterizer
#if canImport(Android)
import Android
#elseif canImport(Glibc)
import Glibc
#endif

/// Seconds on the monotonic clock, the one vsync and touch timestamps use.
public func CACurrentMediaTime() -> CFTimeInterval {
    var ts = timespec()
    clock_gettime(CLOCK_MONOTONIC, &ts)
    return CFTimeInterval(ts.tv_sec) + CFTimeInterval(ts.tv_nsec) / 1e9
}

// MARK: - Implicit animations

/// The animation a property change should get, decided by UIKit (inside `UIView.animate`) or nil.
public struct _ImplicitAnimation {
    public var duration: CFTimeInterval
    public var delay: CFTimeInterval
    public var timing: CAMediaTimingFunction?
    /// Spring parameters, for `animate(…usingSpringWithDamping:…)`.
    public var spring: (damping: CGFloat, velocity: CGFloat)?
    public var completion: (() -> Void)?
    /// When set, makes the animation for a change instead of the defaults above: it gets the layer, the key,
    /// the old model value, the value on screen before the change and the new model value, and returns
    /// the animation (and the key to add it under), or nil for no animation.
    public var factory: ((_ layer: CALayer, _ key: String, _ oldModel: Any?, _ presented: Any?, _ newModel: Any?) -> (CAAnimation, String)?)?
    /// When set, only layers it returns true for take part; the rest get their own actions, as layers
    /// that don't back a view do inside `UIView.animate` on iOS.
    public var appliesTo: ((CALayer) -> Bool)?

    public init(duration: CFTimeInterval, delay: CFTimeInterval = 0, timing: CAMediaTimingFunction? = nil,
                spring: (damping: CGFloat, velocity: CGFloat)? = nil) {
        self.duration = duration
        self.delay = delay
        self.timing = timing
        self.spring = spring
    }
}

extension CALayer {
    /// Set while UIKit's animation block runs: every animatable change then animates from what's on screen.
    nonisolated(unsafe) public static var _implicitAnimation: _ImplicitAnimation?
    /// Called for each animation the block creates, so UIKit can wait for all of them before completing.
    nonisolated(unsafe) public static var _didAddImplicitAnimation: ((CAAnimation) -> Void)?
    /// Called for each animation the block creates, with its layer.
    nonisolated(unsafe) public static var _didAddImplicitLayerAnimation: ((CALayer, CAAnimation) -> Void)?

    nonisolated(unsafe) static var animating = Set<ObjectIdentifier>()
    nonisolated(unsafe) static var animatingLayers: [ObjectIdentifier: Weak] = [:]
    /// Animations removed before they finished, whose delegates hear `finished: false` at the next frame.
    nonisolated(unsafe) static var pendingStops: [CAAnimation] = []
    /// Whether a frame should follow this one for animations (false while they're all paused).
    nonisolated(unsafe) static var animationsNeedFrames = false
    /// When frames last advanced the animations (wall clock), and whether the fallback below is scheduled.
    nonisolated(unsafe) static var lastAdvance: CFTimeInterval = 0
    nonisolated(unsafe) static var fallbackScheduled = false

    /// Animations end on time even when no frames come (headless, or the app's frames stopped), as on iOS,
    /// where the render server runs them: while any are in flight, a main-queue timer advances them whenever
    /// the frame loop hasn't lately. With frames running it does nothing.
    static func scheduleFallbackAdvance() {
        guard !fallbackScheduled else { return }
        fallbackScheduled = true
        let interval = animationsNeedFrames ? 1.0 / 30 : 0.25
        DispatchQueue.main.asyncAfter(deadline: .now() + interval) {
            fallbackScheduled = false
            guard !animatingLayers.isEmpty || !pendingStops.isEmpty else { return }
            let now = CACurrentMediaTime()
            if now - lastAdvance > 1.0 / 20 {
                _advanceAnimations(to: now)
                CATransaction._runCompletions()
            }
            // Nothing moves by itself while every animation is paused: wait for a change (`markDirty`) instead
            // of waking forever.
            guard animationsNeedFrames || !pendingStops.isEmpty else { return }
            scheduleFallbackAdvance()
        }
    }

    /// A property changed from `old`: give it the animation the current context asks for, if any.
    static func _willAnimate(_ layer: CALayer, _ key: String, _ old: Any?) {
        guard !CATransaction.disableActions() else { return }
        let now = layer._localTime(CACurrentMediaTime())
        // What's on screen before the change: the old model value with the animations applied.
        let presented = layer.animationsByKey.isEmpty ? old : layer._applyAnimations(key, to: old, at: now)
        if let implicit = _implicitAnimation, implicit.appliesTo?(layer) ?? true {
            let newValue = layer._modelValue(key)
            if let factory = implicit.factory {
                guard let (anim, animKey) = factory(layer, key, old, presented, newValue) else { return }
                layer.add(anim, forKey: animKey)
                if let stored = layer.animation(forKey: animKey) {
                    _didAddImplicitAnimation?(stored)
                    _didAddImplicitLayerAnimation?(layer, stored)
                }
                return
            }
            let anim: CABasicAnimation
            if let spring = implicit.spring {
                let s = CASpringAnimation(keyPath: key)
                let solver = _SpringSolver.fitting(duration: implicit.duration, dampingRatio: spring.damping, initialVelocity: spring.velocity)
                s.mass = solver.mass; s.stiffness = solver.stiffness; s.damping = solver.damping
                s.initialVelocity = spring.velocity
                anim = s
            } else {
                anim = CABasicAnimation(keyPath: key)
                anim.timingFunction = implicit.timing ?? CAMediaTimingFunction(name: .easeInEaseOut)
            }
            anim.fromValue = presented
            anim.duration = implicit.duration
            anim.beginTime = now + implicit.delay
            anim.fillMode = .backwards
            layer.add(anim, forKey: key)
            if let stored = layer.animation(forKey: key) {
                _didAddImplicitAnimation?(stored)
                _didAddImplicitLayerAnimation?(layer, stored)
            }
            return
        }
        // Outside UIKit's blocks: the layer's action for the key (iOS's implicit animations). Layers that
        // haven't been drawn yet don't animate, as on iOS, where their first commit has nothing to animate from.
        guard layer._isCommitted, let action = layer.action(forKey: key), !(action is NSNull) else { return }
        if let property = action as? CAPropertyAnimation, property.keyPath == nil { property.keyPath = key }
        if let basic = action as? CABasicAnimation, basic.fromValue == nil, basic.toValue == nil, basic.byValue == nil {
            // An action with no values animates from the value on screen to the new one.
            let copy = basic._copy() as! CABasicAnimation
            copy.fromValue = presented
            copy.run(forKey: key, object: layer, arguments: nil)
            return
        }
        action.run(forKey: key, object: layer, arguments: nil)
    }

    /// Whether any layer has an animation in flight (the frame loop keeps vsync coming while so).
    public static var _hasActiveAnimations: Bool { animationsNeedFrames || !pendingStops.isEmpty }

    /// Lets code outside QuartzCore ask for a frame (e.g. after changing an animation's progress).
    public static func _setNeedsFrame() { markDirty() }

    /// Starts and ends animations at `time` and tells their delegates. Call once per frame, before exporting.
    public static func _advanceAnimations(to time: CFTimeInterval) {
        lastAdvance = CACurrentMediaTime()
        var started: [CAAnimation] = []
        var finished: [CAAnimation] = []
        var needsFrames = false
        for (id, weak) in animatingLayers {
            guard let layer = weak.layer else { animatingLayers[id] = nil; animating.remove(id); continue }
            var live = false
            // The layer's own clock (its and its superlayers' begin time, speed and time offset).
            let time = layer._localTime(time)
            let paused = layer._isTimePaused
            // Whether the layer looks different this frame. Paused and hand-driven animations don't move by
            // themselves (whoever changes them asks for a frame), so they mustn't keep frames coming.
            var changed = false
            layer.animationsByKey.removeAll { _, anim in
                if !anim._started, anim._progressOverride != nil || time >= anim.beginTime {
                    anim._started = true
                    started.append(anim)
                    changed = true
                }
                // Finished earlier and kept (filling forwards): it stays, needing no frames.
                if anim._stopped { return false }
                guard anim._isFinished(at: time) else {
                    live = true
                    if !anim._isStatic && !paused { needsFrames = true; changed = true }
                    return false
                }
                finished.append(anim)
                changed = true
                if anim.isRemovedOnCompletion { return true }
                // Kept (filling forwards); it no longer needs frames.
                return false
            }
            if !live {
                animatingLayers[id] = nil
                animating.remove(id)
            }
            if changed { markDirty() }
        }
        animationsNeedFrames = needsFrames
        for anim in started { anim.delegate?.animationDidStart(anim) }
        for anim in finished { anim._stop(finished: true) }
        let stops = pendingStops
        pendingStops = []
        for anim in stops { anim._stop(finished: false) }
    }

    /// The value on screen for an animatable key at `time`, if an animation drives it.
    func _presented(_ key: String, _ time: CFTimeInterval) -> Any? {
        guard animationsByKey.contains(where: { $0.1._drives(key) }) else { return nil }
        return _applyAnimations(key, to: _modelValue(key), at: time)
    }

    /// `base` with the animations of `key` (and of its sub-key paths, such as `position.x`) applied, in the
    /// order they were added: each replaces the value, or adds to it if it's additive.
    func _applyAnimations(_ key: String, to base: Any?, at time: CFTimeInterval) -> Any? {
        var value = base
        for (_, anim) in animationsByKey where anim.isEnabled {
            _apply(anim, key, &value, time)
        }
        return value
    }

    private func _apply(_ anim: CAAnimation, _ key: String, _ value: inout Any?, _ time: CFTimeInterval) {
        switch anim {
        case let group as CAAnimationGroup:
            guard let local = group._childTime(at: time) else { return }
            for child in group.animations ?? [] where child.isEnabled { _apply(child, key, &value, local) }
        case let p as CAPropertyAnimation:
            guard let path = p.keyPath else { return }
            if path == key {
                if let v = p._value(at: time, base: value) { value = v }
            } else if path.hasPrefix(key + ".") {
                let sub = String(path.dropFirst(key.count + 1))
                let current = _subValue(value, sub)
                if let v = p._value(at: time, base: current) { _setSubValue(&value, sub, v) }
            }
        default:
            break
        }
    }

    /// The model value of an animatable key (or key path).
    func _baseModelValue(_ key: String) -> Any? {
        if let dot = key.firstIndex(of: ".") {
            return _subValue(_modelValue(String(key[..<dot])), String(key[key.index(after: dot)...]))
        }
        switch key {
        case "position": return position
        case "bounds": return bounds
        case "frame": return frame
        case "anchorPoint": return anchorPoint
        case "anchorPointZ": return anchorPointZ
        case "opacity": return opacity
        case "transform": return transform
        case "sublayerTransform": return sublayerTransform
        case "backgroundColor": return backgroundColor
        case "cornerRadius": return cornerRadius
        case "borderWidth": return borderWidth
        case "borderColor": return borderColor
        case "shadowOpacity": return shadowOpacity
        case "shadowOffset": return shadowOffset
        case "shadowRadius": return shadowRadius
        case "shadowColor": return shadowColor
        case "shadowPath": return shadowPath
        case "zPosition": return zPosition
        case "contents": return contents
        case "contentsRect": return contentsRect
        case "contentsCenter": return contentsCenter
        case "hidden", "isHidden": return isHidden
        case "masksToBounds": return masksToBounds
        case "backdropBlurRadius": return _backdropBlurRadius
        case "backdropSaturation": return _backdropSaturation
        case "_filters": return _filters
        default: return _otherValues[key]
        }
    }

    /// Sets the model value of a key (or key path), as KVC does on iOS.
    func _baseSetModelValue(_ key: String, _ value: Any?) {
        if let dot = key.firstIndex(of: ".") {
            let root = String(key[..<dot])
            var v = _modelValue(root)
            _setSubValue(&v, String(key[key.index(after: dot)...]), value)
            _setModelValue(root, v)
            return
        }
        switch key {
        case "position": if let p = _cgPoint(value) { position = p }
        case "bounds": if let r = _cgRect(value) { bounds = r }
        case "frame": if let r = _cgRect(value) { frame = r }
        case "anchorPoint": if let p = _cgPoint(value) { anchorPoint = p }
        case "anchorPointZ": if let x = _cgScalar(value) { anchorPointZ = x }
        case "opacity": if let x = _cgScalar(value) { opacity = Float(x) }
        case "transform": if let t = value as? CATransform3D { transform = t }
        case "sublayerTransform": if let t = value as? CATransform3D { sublayerTransform = t }
        case "backgroundColor": backgroundColor = _cgColor(value)
        case "cornerRadius": if let x = _cgScalar(value) { cornerRadius = x }
        case "borderWidth": if let x = _cgScalar(value) { borderWidth = x }
        case "borderColor": borderColor = _cgColor(value)
        case "shadowOpacity": if let x = _cgScalar(value) { shadowOpacity = Float(x) }
        case "shadowOffset": if let s = _cgSize(value) { shadowOffset = s }
        case "shadowRadius": if let x = _cgScalar(value) { shadowRadius = x }
        case "shadowColor": shadowColor = _cgColor(value)
        case "shadowPath": shadowPath = value as? CGPath
        case "zPosition": if let x = _cgScalar(value) { zPosition = x }
        case "contents": contents = value
        case "contentsRect": if let r = _cgRect(value) { contentsRect = r }
        case "contentsCenter": if let r = _cgRect(value) { contentsCenter = r }
        case "hidden", "isHidden": if let b = value as? Bool { isHidden = b }
        case "masksToBounds": if let b = value as? Bool { masksToBounds = b }
        case "backdropBlurRadius": if let x = _cgScalar(value) { _backdropBlurRadius = x }
        case "backdropSaturation": if let x = _cgScalar(value) { _backdropSaturation = x }
        case "_filters": if let f = value as? [_CALayerFilter] { _filters = f }
        default:
            _otherValues[key] = value
            CALayer.markDirty()
        }
    }

}

// MARK: - Timing

extension CAAnimation {
    /// The length of one cycle: `duration`, or a quarter second for 0, as on iOS.
    var _simpleDuration: CFTimeInterval { duration > 0 ? duration : 0.25 }

    var _activeDuration: CFTimeInterval {
        if repeatDuration > 0 { return repeatDuration }
        if repeatCount.isInfinite { return .infinity }
        let period = _simpleDuration * (autoreverses ? 2 : 1)
        return period * CFTimeInterval(repeatCount > 0 ? repeatCount : 1)
    }

    func _localTime(_ parent: CFTimeInterval) -> CFTimeInterval { (parent - beginTime) * CFTimeInterval(speed) + timeOffset }

    /// Paused (speed 0) or driven by hand: it changes only when someone changes it, so needs no frames.
    var _isStatic: Bool { speed == 0 || _progressOverride != nil }

    func _isFinished(at time: CFTimeInterval) -> Bool {
        guard _progressOverride == nil, speed != 0 else { return false }
        if speed < 0 { return time >= beginTime && _localTime(time) <= 0 }
        return _localTime(time) >= _activeDuration
    }

    /// Which cycle the animation is in at `parent` time and the time within it (after autoreversing), or nil
    /// when the animation doesn't apply (before it starts or after it ends, unless it fills).
    func _cycle(at parent: CFTimeInterval) -> (iteration: Int, time: CFTimeInterval)? {
        let d = _simpleDuration
        let active = _activeDuration
        var t = _localTime(parent)
        if t < 0 {
            guard fillMode == .backwards || fillMode == .both else { return nil }
            t = 0
        }
        var atEnd = false
        if t >= active {
            guard fillMode == .forwards || fillMode == .both else { return nil }
            t = active
            atEnd = true
        }
        let period = autoreverses ? 2 * d : d
        var iteration = Int(t / period)
        var within = t - CFTimeInterval(iteration) * period
        // The very end belongs to the last cycle, at its end.
        if atEnd, iteration > 0, within < 1e-9 { iteration -= 1; within = period }
        if autoreverses && within > d { within = 2 * d - within }
        return (iteration, min(max(within, 0), d))
    }

    /// Progress through the curve at `parent` time (past 1 for an overshooting spring), and the cycle.
    func _progress(at parent: CFTimeInterval) -> (p: CGFloat, iteration: Int)? {
        if let o = _progressOverride { return (o, 0) }
        guard let (iteration, t) = _cycle(at: parent) else { return nil }
        if let spring = self as? CASpringAnimation {
            let solver = _SpringSolver(mass: spring.mass, stiffness: spring.stiffness, damping: spring.damping,
                                       initialVelocity: spring.initialVelocity, allowsOverdamping: spring.allowsOverdamping)
            return (CGFloat(solver.progress(t)), iteration)
        }
        let linear = CGFloat(t / _simpleDuration)
        return (timingFunction?.evaluate(linear) ?? linear, iteration)
    }

    /// Whether the animation (or one in its group) animates `key` or a key path under it.
    func _drives(_ key: String) -> Bool {
        switch self {
        case let g as CAAnimationGroup: return (g.animations ?? []).contains { $0._drives(key) }
        case let p as CAPropertyAnimation:
            guard let path = p.keyPath else { return false }
            return path == key || path.hasPrefix(key + ".")
        default: return false
        }
    }

    /// The root keys the animation drives (`position` for `position.x`).
    var _rootKeys: [String] {
        switch self {
        case let g as CAAnimationGroup: return (g.animations ?? []).flatMap(\._rootKeys)
        case let p as CAPropertyAnimation:
            guard let path = p.keyPath else { return [] }
            return [path.split(separator: ".").first.map(String.init) ?? path]
        default: return []
        }
    }
}

extension CAAnimationGroup {
    /// The time its animations see at `parent` time: the group's own time within its cycle.
    func _childTime(at parent: CFTimeInterval) -> CFTimeInterval? {
        let d = _simpleDuration
        if let o = _progressOverride { return CFTimeInterval(o) * d }
        guard let (_, t) = _cycle(at: parent) else { return nil }
        if let f = timingFunction { return CFTimeInterval(f.evaluate(CGFloat(t / d))) * d }
        return t
    }
}

extension CAAnimation {
    /// A shallow copy, the layer's own, as iOS copies animations on `add(_:forKey:)`.
    func _copy() -> CAAnimation {
        let c: CAAnimation
        switch self {
        case let s as CASpringAnimation:
            let n = CASpringAnimation(keyPath: s.keyPath)
            n.mass = s.mass; n.stiffness = s.stiffness; n.damping = s.damping; n.initialVelocity = s.initialVelocity
            n.allowsOverdamping = s.allowsOverdamping
            n.fromValue = s.fromValue; n.toValue = s.toValue; n.byValue = s.byValue
            c = n
        case let b as CABasicAnimation:
            let n = CABasicAnimation(keyPath: b.keyPath)
            n.fromValue = b.fromValue; n.toValue = b.toValue; n.byValue = b.byValue
            c = n
        case let k as CAKeyframeAnimation:
            let n = CAKeyframeAnimation(keyPath: k.keyPath)
            n.values = k.values; n.path = k.path; n.keyTimes = k.keyTimes; n.timingFunctions = k.timingFunctions
            n.calculationMode = k.calculationMode; n.rotationMode = k.rotationMode
            n.tensionValues = k.tensionValues; n.continuityValues = k.continuityValues; n.biasValues = k.biasValues
            c = n
        case let g as CAAnimationGroup:
            let n = CAAnimationGroup()
            n.animations = g.animations?.map { $0._copy() }
            c = n
        case let t as CATransition:
            let n = CATransition()
            n.type = t.type; n.subtype = t.subtype; n.startProgress = t.startProgress; n.endProgress = t.endProgress
            n.filter = t.filter; n._before = t._before
            c = n
        default:
            // A subclass of CAAnimation itself (or of one of the above, which copies as its base class).
            c = CAAnimation()
        }
        if let p = self as? CAPropertyAnimation, let q = c as? CAPropertyAnimation {
            q.isAdditive = p.isAdditive; q.isCumulative = p.isCumulative; q.valueFunction = p.valueFunction
        }
        c.timingFunction = timingFunction; c.delegate = delegate; c.isRemovedOnCompletion = isRemovedOnCompletion
        c.beginTime = beginTime; c.duration = duration; c.speed = speed; c.timeOffset = timeOffset
        c.repeatCount = repeatCount; c.repeatDuration = repeatDuration; c.autoreverses = autoreverses; c.fillMode = fillMode
        c.preferredFrameRateRange = preferredFrameRateRange; c.isEnabled = isEnabled
        c._values = _values; c._progressOverride = _progressOverride
        return c
    }
}

// MARK: - Values

extension CAPropertyAnimation {
    /// The animated value at `time`, given the value underneath (the model, or earlier animations').
    func _value(at time: CFTimeInterval, base: Any?) -> Any? {
        guard let (p, iteration) = _progress(at: time) else { return nil }
        var v: Any?
        switch self {
        case let k as CAKeyframeAnimation:
            guard let kv = k._keyframeValue(min(max(p, 0), 1)) else { return nil }
            v = kv
            if isCumulative, iteration > 0, let first = k._keyframeValue(0), let last = k._keyframeValue(1),
               let delta = _subtract(last, first) {
                v = _add(v, _scale(delta, CGFloat(iteration)))
            }
        case let b as CABasicAnimation:
            var from = _unwrap(b.fromValue), to = _unwrap(b.toValue)
            let by = _unwrap(b.byValue)
            if from == nil && to == nil {
                from = base
                to = by.map { _add(base, $0) } ?? base
            } else if from == nil {
                from = by != nil ? _subtract(to, by) : (isAdditive ? _zero(like: to) : base)
            } else if to == nil {
                to = by.map { _add(from, $0) } ?? (isAdditive ? _zero(like: from) : base)
            }
            v = _interpolate(from, to, p)
            if isCumulative, iteration > 0, let delta = _subtract(to, from) {
                v = _add(v, _scale(delta, CGFloat(iteration)))
            }
        default:
            return nil
        }
        if let vf = valueFunction, let t = vf._transform(v) { v = t }
        if isAdditive { v = _add(base, v) }
        return v
    }
}

extension CAKeyframeAnimation {
    /// The value at progress `p`, with the key times, timing functions and calculation mode applied.
    func _keyframeValue(_ p: CGFloat) -> Any? {
        if let path {
            let poly = _sampler(path)
            return poly.isEmpty ? nil : poly.point(at: _pathFraction(p, poly))
        }
        guard let values = values?.map({ _unwrap($0) }), !values.isEmpty else { return nil }
        let n = values.count
        if n == 1 { return values[0] }
        if calculationMode == .discrete {
            let times = keyTimes?.map { CGFloat($0.doubleValue) }
            if let times, times.count >= n {
                var i = 0
                while i + 1 < min(times.count, n) && p >= times[i + 1] { i += 1 }
                return values[min(i, n - 1)]
            }
            return values[min(Int(p * CGFloat(n)), n - 1)]
        }
        let paced = calculationMode == .paced || calculationMode == .cubicPaced
        var times: [CGFloat]
        if paced {
            var lengths: [CGFloat] = [0]
            for i in 1..<n { lengths.append(lengths[i - 1] + _distance(values[i - 1], values[i])) }
            let total = lengths[n - 1]
            times = total > 0 ? lengths.map { $0 / total } : (0..<n).map { CGFloat($0) / CGFloat(n - 1) }
        } else if let k = keyTimes, k.count == n {
            times = k.map { CGFloat($0.doubleValue) }
        } else {
            times = (0..<n).map { CGFloat($0) / CGFloat(n - 1) }
        }
        var i = 0
        while i < n - 2 && p > times[i + 1] { i += 1 }
        if p <= times[0] { return values[0] }
        if p >= times[n - 1] { return values[n - 1] }
        let span = max(times[i + 1] - times[i], 1e-9)
        var local = min(1, max(0, (p - times[i]) / span))
        if !paced, let fs = timingFunctions, !fs.isEmpty { local = fs[min(i, fs.count - 1)].evaluate(local) }
        if calculationMode == .cubic || calculationMode == .cubicPaced,
           let spline = _cubicValue(values, i, local) { return spline }
        return _interpolate(values[i], values[i + 1], local)
    }

    private func _sampler(_ path: CGPath) -> _PathSampler {
        if let cache = _samplerCache, cache.path === path { return cache.sampler }
        let sampler = _PathSampler(path)
        _samplerCache = (path, sampler)
        return sampler
    }

    /// Kochanek–Bartels (with the default tension, continuity and bias of 0, Catmull–Rom) between key `i`
    /// and `i + 1`, for values that are vectors of numbers.
    private func _cubicValue(_ values: [Any?], _ i: Int, _ t: CGFloat) -> Any? {
        let n = values.count
        guard let p1 = _vector(values[i]), let p2 = _vector(values[i + 1]),
              let p0 = _vector(values[max(i - 1, 0)]), let p3 = _vector(values[min(i + 2, n - 1)]),
              p0.count == p1.count, p1.count == p2.count, p2.count == p3.count else { return nil }
        func param(_ a: [NSNumber]?, _ k: Int) -> Double { a.map { k < $0.count ? $0[k].doubleValue : 0 } ?? 0 }
        let t1 = param(tensionValues, i), c1 = param(continuityValues, i), b1 = param(biasValues, i)
        let t2 = param(tensionValues, i + 1), c2 = param(continuityValues, i + 1), b2 = param(biasValues, i + 1)
        let tt = Double(t), t2_ = tt * tt, t3 = t2_ * tt
        let h00 = 2 * t3 - 3 * t2_ + 1, h10 = t3 - 2 * t2_ + tt, h01 = -2 * t3 + 3 * t2_, h11 = t3 - t2_
        var out = [Double](repeating: 0, count: p1.count)
        for j in 0..<p1.count {
            let dOut = (1 - t1) * (1 + b1) * (1 + c1) / 2 * (p1[j] - p0[j]) + (1 - t1) * (1 - b1) * (1 - c1) / 2 * (p2[j] - p1[j])
            let dIn = (1 - t2) * (1 + b2) * (1 - c2) / 2 * (p2[j] - p1[j]) + (1 - t2) * (1 - b2) * (1 + c2) / 2 * (p3[j] - p2[j])
            out[j] = h00 * p1[j] + h10 * dOut + h01 * p2[j] + h11 * dIn
        }
        return _fromVector(out, like: values[i])
    }

    /// Progress `p` as a fraction of the path's length: paced (or without key times) it's even along the
    /// whole path; otherwise the key times fall on the path's vertices.
    func _pathFraction(_ p: CGFloat, _ poly: _PathSampler) -> CGFloat {
        let n = poly.vertexFractions.count
        if calculationMode == .paced || calculationMode == .cubicPaced { return p }
        guard let k = keyTimes, k.count == n, n > 1 else {
            // Without key times each segment of the path gets the same time.
            guard n > 1 else { return p }
            let seg = min(Int(p * CGFloat(n - 1)), n - 2)
            var local = p * CGFloat(n - 1) - CGFloat(seg)
            if let fs = timingFunctions, !fs.isEmpty { local = fs[min(seg, fs.count - 1)].evaluate(local) }
            if calculationMode == .discrete { return poly.vertexFractions[local >= 1 ? seg + 1 : seg] }
            let a = poly.vertexFractions[seg], b = poly.vertexFractions[seg + 1]
            return a + (b - a) * local
        }
        let times = k.map { CGFloat($0.doubleValue) }
        var i = 0
        while i < n - 2 && p > times[i + 1] { i += 1 }
        if p <= times[0] { return 0 }
        if p >= times[n - 1] { return 1 }
        var local = min(1, max(0, (p - times[i]) / max(times[i + 1] - times[i], 1e-9)))
        if let fs = timingFunctions, !fs.isEmpty { local = fs[min(i, fs.count - 1)].evaluate(local) }
        if calculationMode == .discrete { return poly.vertexFractions[i] }
        let a = poly.vertexFractions[i], b = poly.vertexFractions[i + 1]
        return a + (b - a) * local
    }

    /// The direction of the path at progress `p`, for `rotationMode`.
    func _pathAngle(_ p: CGFloat) -> CGFloat? {
        guard rotationMode != nil, let path else { return nil }
        let poly = _sampler(path)
        guard !poly.isEmpty else { return nil }
        var a = poly.angle(at: _pathFraction(min(max(p, 0), 1), poly))
        if rotationMode == .rotateAutoReverse { a += .pi }
        return a
    }
}

/// A path flattened to line segments, measured by length.
struct _PathSampler {
    var points: [CGPoint] = []
    /// Cumulative length at each point.
    var lengths: [CGFloat] = []
    /// The fraction of the length at each of the path's own vertices (element end points).
    var vertexFractions: [CGFloat] = []
    var isEmpty: Bool { points.isEmpty }

    init(_ path: CGPath) {
        var current = CGPoint.zero, start = CGPoint.zero
        var vertexIndices: [Int] = []
        func add(_ p: CGPoint) {
            if let last = points.last {
                lengths.append(lengths.last! + ((p.x - last.x) * (p.x - last.x) + (p.y - last.y) * (p.y - last.y)).squareRoot())
            } else {
                lengths.append(0)
            }
            points.append(p)
        }
        for e in path.elements {
            switch e {
            case .moveToPoint(let p):
                // A move jumps; it doesn't add length.
                if points.isEmpty { add(p) } else { points.append(p); lengths.append(lengths.last!) }
                current = p; start = p
            case .addLineToPoint(let p):
                if points.isEmpty { add(current) }
                add(p); current = p
            case .addQuadCurveToPoint(let c, let p):
                if points.isEmpty { add(current) }
                for i in 1...16 {
                    let t = CGFloat(i) / 16, u = 1 - t
                    add(CGPoint(x: u * u * current.x + 2 * u * t * c.x + t * t * p.x, y: u * u * current.y + 2 * u * t * c.y + t * t * p.y))
                }
                current = p
            case .addCurveToPoint(let c1, let c2, let p):
                if points.isEmpty { add(current) }
                for i in 1...24 {
                    let t = CGFloat(i) / 24, u = 1 - t
                    let a = u * u * u, b = 3 * u * u * t, c = 3 * u * t * t, d = t * t * t
                    add(CGPoint(x: a * current.x + b * c1.x + c * c2.x + d * p.x, y: a * current.y + b * c1.y + c * c2.y + d * p.y))
                }
                current = p
            case .closeSubpath:
                add(start); current = start
            }
            vertexIndices.append(points.count - 1)
        }
        let total = lengths.last ?? 0
        vertexFractions = vertexIndices.map { total > 0 ? lengths[$0] / total : 0 }
    }

    private func segment(at f: CGFloat) -> (Int, CGFloat) {
        let total = lengths.last ?? 0
        guard points.count > 1, total > 0 else { return (0, 0) }
        let target = min(max(f, 0), 1) * total
        var lo = 0, hi = lengths.count - 1
        while lo + 1 < hi {
            let mid = (lo + hi) / 2
            if lengths[mid] <= target { lo = mid } else { hi = mid }
        }
        let span = lengths[hi] - lengths[lo]
        return (lo, span > 0 ? (target - lengths[lo]) / span : 0)
    }

    func point(at f: CGFloat) -> CGPoint {
        guard points.count > 1 else { return points.first ?? .zero }
        let (i, t) = segment(at: f)
        let a = points[i], b = points[min(i + 1, points.count - 1)]
        return CGPoint(x: a.x + (b.x - a.x) * t, y: a.y + (b.y - a.y) * t)
    }

    func angle(at f: CGFloat) -> CGFloat {
        guard points.count > 1 else { return 0 }
        var (i, _) = segment(at: f)
        // Skip zero-length steps (moves, repeated points).
        var j = min(i + 1, points.count - 1)
        while j < points.count - 1 && points[j] == points[i] { j += 1 }
        while i > 0 && points[j] == points[i] { i -= 1 }
        return atan2(points[j].y - points[i].y, points[j].x - points[i].x)
    }
}

// MARK: - Value math

func _cgScalar(_ v: Any?) -> CGFloat? {
    switch v {
    case let x as CGFloat: return x
    case let x as Double: return CGFloat(x)
    case let x as Float: return CGFloat(x)
    case let x as Int: return CGFloat(x)
    case let x as NSNumber: return CGFloat(x.doubleValue)
    default: return nil
    }
}

private func _isNSValueOf(_ v: NSValue, _ kind: String) -> Bool {
    // A CGRect encoding also contains the names of its CGPoint and CGSize fields.
    let tag = String(cString: v.objCType).prefix { $0 != "=" }
    return tag == "{CG\(kind)" || tag == "{_NS\(kind)" || tag == "{NS\(kind)"
}

func _cgPoint(_ v: Any?) -> CGPoint? {
    if let p = v as? CGPoint { return p }
    if let n = v as? NSValue, !(n is NSNumber), _isNSValueOf(n, "Point") { return n.pointValue }
    return nil
}

func _cgSize(_ v: Any?) -> CGSize? {
    if let s = v as? CGSize { return s }
    if let n = v as? NSValue, !(n is NSNumber), _isNSValueOf(n, "Size") { return n.sizeValue }
    return nil
}

func _cgRect(_ v: Any?) -> CGRect? {
    if let r = v as? CGRect { return r }
    if let n = v as? NSValue, !(n is NSNumber), _isNSValueOf(n, "Rect") { return n.rectValue }
    return nil
}

func _cgColor(_ v: Any?) -> CGColor? {
    guard let v else { return nil }
    if let c = v as? CGColor { return c }
    // `UIColor` (or anything with a `cgColor`) passed where a CGColor goes, as iOS apps sometimes do by mistake.
    for case let (label?, value) in Mirror(reflecting: v).children where label == "cgColor" { return value as? CGColor }
    return nil
}

/// NSValue and NSNumber wrappers unwrapped to the geometry types (numbers stay numbers).
func _unwrap(_ v: Any?) -> Any? {
    guard let v else { return nil }
    if v is NSNumber { return v }
    if let n = v as? NSValue {
        if let p = _cgPoint(n) { return p }
        if let s = _cgSize(n) { return s }
        if let r = _cgRect(n) { return r }
    }
    return v
}

/// The value as numbers, for interpolation, or nil if it isn't numeric.
func _vector(_ v: Any?) -> [Double]? {
    let v = _unwrap(v)
    if let x = _cgScalar(v) { return [Double(x)] }
    switch v {
    case let p as CGPoint: return [Double(p.x), Double(p.y)]
    case let s as CGSize: return [Double(s.width), Double(s.height)]
    // The raw fields: a difference of rects can have a negative size, which minX and width would standardize away.
    case let r as CGRect: return [Double(r.origin.x), Double(r.origin.y), Double(r.size.width), Double(r.size.height)]
    case let c as CGColor:
        let x = c.rgba
        return [Double(x.r), Double(x.g), Double(x.b), Double(x.a)]
    case let t as CATransform3D:
        return [t.m11, t.m12, t.m13, t.m14, t.m21, t.m22, t.m23, t.m24, t.m31, t.m32, t.m33, t.m34, t.m41, t.m42, t.m43, t.m44].map(Double.init)
    case let a as CGAffineTransform: return [a.a, a.b, a.c, a.d, a.tx, a.ty].map(Double.init)
    case let colors as [CGColor]: return colors.flatMap { c -> [Double] in let x = c.rgba; return [x.r, x.g, x.b, x.a].map(Double.init) }
    case let array as [Any]:
        var out: [Double] = []
        for e in array {
            guard let x = _cgScalar(e) else { return nil }
            out.append(Double(x))
        }
        return out
    default: return nil
    }
}

/// Numbers back into a value of the same type as `like`.
func _fromVector(_ v: [Double], like: Any?) -> Any? {
    let like = _unwrap(like)
    func f(_ i: Int) -> CGFloat { i < v.count ? CGFloat(v[i]) : 0 }
    switch like {
    case is CGFloat: return f(0)
    case is Double: return v.first ?? 0
    case is Float: return Float(f(0))
    case is Int: return f(0)
    case is NSNumber: return NSNumber(value: v.first ?? 0)
    case is CGPoint: return CGPoint(x: f(0), y: f(1))
    case is CGSize: return CGSize(width: f(0), height: f(1))
    case is CGRect: return CGRect(x: f(0), y: f(1), width: f(2), height: f(3))
    case is CGColor:
        func c(_ i: Int) -> CGFloat { min(max(f(i), 0), 1) }
        return CGColor(red: c(0), green: c(1), blue: c(2), alpha: c(3))
    case is CATransform3D:
        return CATransform3D(m11: f(0), m12: f(1), m13: f(2), m14: f(3), m21: f(4), m22: f(5), m23: f(6), m24: f(7),
                             m31: f(8), m32: f(9), m33: f(10), m34: f(11), m41: f(12), m42: f(13), m43: f(14), m44: f(15))
    case is CGAffineTransform: return CGAffineTransform(a: f(0), b: f(1), c: f(2), d: f(3), tx: f(4), ty: f(5))
    case is [CGColor]:
        return stride(from: 0, to: v.count - 3, by: 4).map { i in
            CGColor(red: min(max(f(i), 0), 1), green: min(max(f(i + 1), 0), 1), blue: min(max(f(i + 2), 0), 1), alpha: min(max(f(i + 3), 0), 1))
        }
    case let array as [Any]:
        if array.first is NSNumber { return v.map { NSNumber(value: $0) } }
        if array.first is Double { return v }
        if array.first is Float { return v.map { Float($0) } }
        return v.map { CGFloat($0) }
    default: return nil
    }
}

func _interpolate(_ a: Any?, _ b: Any?, _ t: CGFloat) -> Any? {
    let a = _unwrap(a), b = _unwrap(b)
    switch (a, b) {
    case let (x as CATransform3D, y as CATransform3D): return _interpolateTransform(x, y, t)
    case let (x as [_CALayerFilter], y as [_CALayerFilter]): return _interpolateFilters(x, y, t)
    case let (x as CGPath, y as CGPath): return _interpolatePath(x, y, t)
    case (nil, let y as CGColor):
        let q = y.rgba
        return CGColor(red: q.r, green: q.g, blue: q.b, alpha: q.a * min(max(t, 0), 1))
    case (let x as CGColor, nil):
        let p = x.rgba
        return CGColor(red: p.r, green: p.g, blue: p.b, alpha: p.a * (1 - min(max(t, 0), 1)))
    default:
        if let x = _vector(a), let y = _vector(b), x.count == y.count {
            let tt = Double(t)
            return _fromVector(zip(x, y).map { $0 + ($1 - $0) * tt }, like: a)
        }
        return t < 0.5 ? a : b
    }
}

/// Filter lists of the same kinds interpolate filter by filter (radii, and the matrices entry by entry); others
/// switch halfway.
func _interpolateFilters(_ a: [_CALayerFilter], _ b: [_CALayerFilter], _ t: CGFloat) -> [_CALayerFilter] {
    guard a.count == b.count else { return t < 0.5 ? a : b }
    let f = Float(t)
    var out: [_CALayerFilter] = []
    for (x, y) in zip(a, b) {
        switch (x, y) {
        case let (.colorMatrix(p), .colorMatrix(q)):
            func mix(_ u: SIMD4<Float>, _ v: SIMD4<Float>) -> SIMD4<Float> { u + (v - u) * f }
            out.append(.colorMatrix(ColorMatrix(r: mix(p.r, q.r), g: mix(p.g, q.g), b: mix(p.b, q.b), a: mix(p.a, q.a),
                                                offset: mix(p.offset, q.offset))))
        case let (.blur(r, o), .blur(s, p)) where o == p:
            out.append(.blur(radius: r + (s - r) * f, opaque: o))
        default:
            return t < 0.5 ? a : b
        }
    }
    return out
}

/// Paths with the same elements interpolate point by point; others switch halfway.
func _interpolatePath(_ a: CGPath, _ b: CGPath, _ t: CGFloat) -> CGPath {
    guard a.elements.count == b.elements.count else { return t < 0.5 ? a : b }
    func mix(_ p: CGPoint, _ q: CGPoint) -> CGPoint { CGPoint(x: p.x + (q.x - p.x) * t, y: p.y + (q.y - p.y) * t) }
    let path = CGMutablePath()
    for (e, f) in zip(a.elements, b.elements) {
        switch (e, f) {
        case let (.moveToPoint(p), .moveToPoint(q)): path.move(to: mix(p, q))
        case let (.addLineToPoint(p), .addLineToPoint(q)): path.addLine(to: mix(p, q))
        case let (.addQuadCurveToPoint(c, p), .addQuadCurveToPoint(d, q)): path.addQuadCurve(to: mix(p, q), control: mix(c, d))
        case let (.addCurveToPoint(c1, c2, p), .addCurveToPoint(d1, d2, q)):
            path.addCurve(to: mix(p, q), control1: mix(c1, d1), control2: mix(c2, d2))
        case (.closeSubpath, .closeSubpath): path.closeSubpath()
        default: return t < 0.5 ? a : b
        }
    }
    return path
}

func _add(_ a: Any?, _ b: Any?) -> Any? {
    let a = _unwrap(a), b = _unwrap(b)
    if let x = a as? CATransform3D, let y = b as? CATransform3D { return CATransform3DConcat(y, x) }
    guard let a else { return b }
    guard let b else { return a }
    if let x = _vector(a), let y = _vector(b), x.count == y.count { return _fromVector(zip(x, y).map { $0 + $1 }, like: a) }
    return b
}

func _subtract(_ a: Any?, _ b: Any?) -> Any? {
    let a = _unwrap(a), b = _unwrap(b)
    if let x = a as? CATransform3D, let y = b as? CATransform3D { return CATransform3DConcat(x, CATransform3DInvert(y)) }
    if let x = _vector(a), let y = _vector(b), x.count == y.count { return _fromVector(zip(x, y).map { $0 - $1 }, like: a) }
    return nil
}

func _scale(_ a: Any?, _ s: CGFloat) -> Any? {
    if let x = _vector(a) { return _fromVector(x.map { $0 * Double(s) }, like: a) }
    return a
}

/// Value arithmetic for code outside QuartzCore that builds animations (UIKit's additive view animations).
public enum _CAValueMath {
    /// `a − b`: for transforms, `D` with `D · b = a`; nil if the values don't subtract (or `b` isn't invertible).
    public static func subtract(_ a: Any?, _ b: Any?) -> Any? {
        if let y = _unwrap(b) as? CATransform3D {
            // A singular transform (a scale of 0) has no inverse to take the difference with.
            let check = CATransform3DConcat(CATransform3DInvert(y), y).rows
            for i in 0..<4 { for j in 0..<4 where abs(check[i][j] - (i == j ? 1 : 0)) > 1e-6 { return nil } }
        }
        return _subtract(a, b)
    }
    public static func zero(like v: Any?) -> Any? { _zero(like: v) }
    public static func interpolate(_ a: Any?, _ b: Any?, _ t: CGFloat) -> Any? { _interpolate(a, b, t) }
    public static func add(_ a: Any?, _ b: Any?) -> Any? { _add(a, b) }
    public static func distance(_ a: Any?, _ b: Any?) -> CGFloat { _distance(a, b) }
}

/// The additive identity for a value's type.
func _zero(like v: Any?) -> Any? {
    if _unwrap(v) is CATransform3D { return CATransform3DIdentity }
    if let x = _vector(v) { return _fromVector([Double](repeating: 0, count: x.count), like: v) }
    return nil
}

func _distance(_ a: Any?, _ b: Any?) -> CGFloat {
    guard let x = _vector(a), let y = _vector(b), x.count == y.count else { return 1 }
    return CGFloat(zip(x, y).reduce(0) { $0 + ($1.0 - $1.1) * ($1.0 - $1.1) }.squareRoot())
}

/// A part of a value: `x` of a point, `size.width` of a rect, `rotation.z` of a transform.
func _subValue(_ value: Any?, _ sub: String) -> Any? {
    let value = _unwrap(value)
    switch value {
    case let t as CATransform3D: return _TransformComponents(t).value(sub)
    case let p as CGPoint:
        switch sub { case "x": return p.x; case "y": return p.y; default: return nil }
    case let s as CGSize:
        switch sub { case "width": return s.width; case "height": return s.height; default: return nil }
    case let r as CGRect:
        switch sub {
        case "origin": return r.origin
        case "size": return r.size
        case "origin.x": return r.origin.x
        case "origin.y": return r.origin.y
        case "size.width": return r.width
        case "size.height": return r.height
        default: return nil
        }
    default: return nil
    }
}

func _setSubValue(_ value: inout Any?, _ sub: String, _ v: Any?) {
    switch _unwrap(value) {
    case let t as CATransform3D:
        var c = _TransformComponents(t)
        c.set(sub, v)
        value = c.transform
    case var p as CGPoint:
        guard let x = _cgScalar(v) else { return }
        if sub == "x" { p.x = x } else if sub == "y" { p.y = x }
        value = p
    case var s as CGSize:
        guard let x = _cgScalar(v) else { return }
        if sub == "width" { s.width = x } else if sub == "height" { s.height = x }
        value = s
    case var r as CGRect:
        switch sub {
        case "origin": if let p = _cgPoint(v) { r.origin = p }
        case "size": if let s = _cgSize(v) { r.size = s }
        case "origin.x": if let x = _cgScalar(v) { r.origin.x = x }
        case "origin.y": if let x = _cgScalar(v) { r.origin.y = x }
        case "size.width": if let x = _cgScalar(v) { r.size.width = x }
        case "size.height": if let x = _cgScalar(v) { r.size.height = x }
        default: break
        }
        value = r
    default: break
    }
}

// MARK: - Render tree

extension CALayer {
    /// The model values with this frame's animations applied.
    struct _Presented {
        var bounds: CGRect, position: CGPoint, zPosition: CGFloat, anchorPoint: CGPoint, transform: CATransform3D
        var sublayerTransform: CATransform3D, opacity: Float, backgroundColor: CGColor?, cornerRadius: CGFloat
        var borderWidth: CGFloat, borderColor: CGColor?, shadowColor: CGColor?, shadowOpacity: Float
        var shadowOffset: CGSize, shadowRadius: CGFloat, shadowPath: CGPath?, contentsRect: CGRect
        var backdropBlurRadius: CGFloat, backdropSaturation: CGFloat
    }

    /// The presented values at `time`.
    func _presentedValues(at time: CFTimeInterval) -> _Presented {
        var s = _Presented(bounds: bounds, position: position, zPosition: zPosition, anchorPoint: anchorPoint, transform: transform,
                           sublayerTransform: sublayerTransform, opacity: opacity, backgroundColor: backgroundColor,
                           cornerRadius: cornerRadius, borderWidth: borderWidth, borderColor: borderColor, shadowColor: shadowColor,
                           shadowOpacity: shadowOpacity, shadowOffset: shadowOffset, shadowRadius: shadowRadius, shadowPath: shadowPath,
                           contentsRect: contentsRect, backdropBlurRadius: _backdropBlurRadius, backdropSaturation: _backdropSaturation)
        guard !animationsByKey.isEmpty else { return _motionOffsets == nil ? s : _applyingMotionOffsets(s) }
        let keys = Set(animationsByKey.flatMap { $0.1._rootKeys })
        func v<T>(_ key: String, _ model: T) -> T {
            guard keys.contains(key), let x = _applyAnimations(key, to: model, at: time) as? T else { return model }
            return x
        }
        func color(_ key: String, _ model: CGColor?) -> CGColor? {
            guard keys.contains(key) else { return model }
            return _cgColor(_applyAnimations(key, to: model, at: time))
        }
        func scalar(_ key: String, _ model: CGFloat) -> CGFloat {
            guard keys.contains(key) else { return model }
            return _cgScalar(_applyAnimations(key, to: model, at: time)) ?? model
        }
        s.bounds = v("bounds", s.bounds)
        s.position = v("position", s.position)
        s.zPosition = scalar("zPosition", s.zPosition)
        s.anchorPoint = v("anchorPoint", s.anchorPoint)
        s.transform = v("transform", s.transform)
        s.sublayerTransform = v("sublayerTransform", s.sublayerTransform)
        s.opacity = Float(scalar("opacity", CGFloat(s.opacity)))
        s.backgroundColor = color("backgroundColor", s.backgroundColor)
        s.cornerRadius = max(0, scalar("cornerRadius", s.cornerRadius))
        s.borderWidth = max(0, scalar("borderWidth", s.borderWidth))
        s.borderColor = color("borderColor", s.borderColor)
        s.shadowColor = color("shadowColor", s.shadowColor)
        s.shadowOpacity = Float(scalar("shadowOpacity", CGFloat(s.shadowOpacity)))
        s.shadowOffset = v("shadowOffset", s.shadowOffset)
        s.shadowRadius = max(0, scalar("shadowRadius", s.shadowRadius))
        if keys.contains("shadowPath") { s.shadowPath = _applyAnimations("shadowPath", to: s.shadowPath, at: time) as? CGPath }
        s.contentsRect = v("contentsRect", s.contentsRect)
        s.backdropBlurRadius = max(0, scalar("backdropBlurRadius", s.backdropBlurRadius))
        s.backdropSaturation = scalar("backdropSaturation", s.backdropSaturation)
        // A keyframe animation along a path that turns the layer to follow it.
        for (_, anim) in animationsByKey {
            guard let k = anim as? CAKeyframeAnimation, k.keyPath == "position", k.rotationMode != nil,
                  let (p, _) = k._progress(at: time), let angle = k._pathAngle(p) else { continue }
            s.transform = CATransform3DConcat(CATransform3DMakeRotation(angle, 0, 0, 1), s.transform)
        }
        return _motionOffsets == nil ? s : _applyingMotionOffsets(s)
    }

    /// Snapshots the layer tree as it should look at `time` (animations applied) for the compositor.
    public func _renderNode(at parentTime: CFTimeInterval) -> RenderNode? {
        _isCommitted = true
        // Animations, and sublayers, run on the layer's own clock.
        let time = _timeFromParent(parentTime)
        // A layer hidden outside portals (a context menu's lifted source) draws only inside one.
        guard !isHidden, !_isHiddenOutsidePortal || CALayer._drawingPortal > 0 else { _lastRendered = nil; return nil }
        let s = _presentedValues(at: time)
        guard s.opacity > 0.001 else { _lastRendered = nil; return nil }

        var node = RenderNode()
        let bounds = s.bounds
        let w = bounds.width, h = bounds.height
        node.bounds = SIMD4(Float(bounds.minX), Float(bounds.minY), Float(w), Float(h))
        let ax = bounds.minX + s.anchorPoint.x * w, ay = bounds.minY + s.anchorPoint.y * h
        node.transform = Matrix4.translation(Float(-ax), Float(-ay), Float(-anchorPointZ))
            .concat(s.transform._matrix)
            .concat(.translation(Float(s.position.x), Float(s.position.y), Float(s.zPosition)))
        node.opacity = s.opacity
        node.backgroundColor = s.backgroundColor?._premultiplied
        node.cornerRadius = Float(s.cornerRadius)
        node.maskedCorners = UInt8(truncatingIfNeeded: maskedCorners.rawValue)
        if let radii = _cornerRadii { node.cornerRadii = radii; node.cornerRadius = radii.max() }
        if _usesSuperlayerCorners, let parent = superlayer {
            // `parentTime` is the superlayer's own time, so its corner radius animates in step.
            node.cornerRadius = Float(parent._presentedValues(at: parentTime).cornerRadius)
            node.maskedCorners = UInt8(truncatingIfNeeded: parent.maskedCorners.rawValue)
            node.cornerRadii = parent._cornerRadii
            if let radii = parent._cornerRadii { node.cornerRadius = radii.max() }
        }
        node.borderWidth = Float(s.borderWidth)
        node.borderColor = s.borderColor?._premultiplied ?? .black
        node.masksToBounds = masksToBounds
        node.filters = animationsByKey.isEmpty ? _filters : (_applyAnimations("_filters", to: _filters, at: time) as? [_CALayerFilter] ?? _filters)
        node.isolatesGroup = _isolatesGroup
        if s.backdropBlurRadius > 0.01 || abs(s.backdropSaturation - 1) > 0.001 {
            node.backdrop = RenderNode.Backdrop(radius: Float(s.backdropBlurRadius), saturation: Float(s.backdropSaturation))
        }

        if s.shadowOpacity > 0, let color = s.shadowColor {
            let offset = s.shadowOffset
            let rect = s.shadowPath?.boundingBox ?? bounds
            node.shadow = RenderNode.Shadow(color: color._premultiplied.scaled(s.shadowOpacity), radius: Float(s.shadowRadius),
                                            offset: SIMD2(Float(offset.width), Float(offset.height)),
                                            rect: SIMD4(Float(rect.minX), Float(rect.minY), Float(rect.width), Float(rect.height)),
                                            cornerRadius: s.shadowPath == nil ? node.cornerRadius : Float(_shadowPathRadius(s.shadowPath!)),
                                            excludesShape: _shadowExcludesShape)
        }

        if let dynamic = _dynamicContents(at: time, bounds: bounds) {
            node.contents = dynamic
        } else if let image = contents as? CGImage, image.width > 0, image.height > 0 {
            node.contents = _contentsNode(image, bounds: bounds, contentsRect: s.contentsRect)
            // A `contents` animation between two images crossfades them.
            if let fade = _contentsCrossfade(at: time, bounds: bounds, contentsRect: s.contentsRect) {
                node.contents = nil
                node.children.append(contentsOf: fade)
            }
        }

        let sublayerMatrix: Matrix4? = CATransform3DIsIdentity(s.sublayerTransform) ? nil
            : Matrix4.translation(Float(-ax), Float(-ay)).concat(s.sublayerTransform._matrix).concat(.translation(Float(ax), Float(ay)))
        var children = node.children
        _renderSublayers(at: time, sublayerMatrix: sublayerMatrix, into: &children)
        // A portal (`_portalSource`, UIKit's context menu preview) mirrors its source's tree, scaled to its bounds.
        // A portal inside a portal isn't drawn, so a source that contains its own portal can't recurse.
        if CALayer._drawingPortal == 0, let source = _portalSource, source !== self, source.bounds.width > 0, source.bounds.height > 0 {
            CALayer._drawingPortal += 1
            if var mirror = source._renderNode(at: time) {
                let sb = source.bounds
                mirror.transform = Matrix4.translation(Float(-sb.minX), Float(-sb.minY))
                    .concat(.scale(Float(w / sb.width), Float(h / sb.height)))
                    .concat(.translation(Float(bounds.minX), Float(bounds.minY)))
                children.append(mirror)
            }
            CALayer._drawingPortal -= 1
        }
        node.children = children

        if let mask, !_drawsMaskItself, let maskNode = mask._renderNode(at: time) {
            // Masks are drawn as clips: the mask layer's frame (and corner radius) bounds what shows. A shape layer
            // masks with its path, which (as on iOS) counts outside the shape layer's own bounds: its bounding box,
            // with the corners of a rounded rect or an ellipse.
            node.masksToBounds = true
            let m = maskNode.transform
            var shape = maskNode.bounds, shapeRadius = maskNode.cornerRadius
            if let shapeLayer = mask as? CAShapeLayer, let path = shapeLayer.path, !path.isEmpty, shapeLayer.fillColor != nil {
                let box = path.boundingBox
                shape = SIMD4(Float(box.minX), Float(box.minY), Float(box.width), Float(box.height))
                shapeRadius = Float(_cornerRadius(of: path))
            }
            let r = m.bounds(of: shape)
            if m.isAxisAligned, r.x != node.bounds.x || r.y != node.bounds.y || r.z != node.bounds.x + node.bounds.z || r.w != node.bounds.y + node.bounds.w {
                // A mask that isn't the layer's bounds: draw the content in a clipping child the size of the mask. A
                // larger mask shows sublayers outside the bounds, as a layer that doesn't mask to its bounds does.
                var clipper = RenderNode()
                clipper.bounds = SIMD4(r.x, r.y, r.z - r.x, r.w - r.y)
                clipper.cornerRadius = shapeRadius * m.approximateScale
                clipper.masksToBounds = true
                clipper.transform = Matrix4.translation(0, 0)
                // The layer's own background and contents go inside the clip too.
                var holder = RenderNode()
                holder.bounds = node.bounds
                holder.contents = node.contents
                holder.backgroundColor = node.backgroundColor
                holder.cornerRadius = node.cornerRadius
                holder.maskedCorners = node.maskedCorners
                clipper.children = [holder] + node.children
                node.contents = nil
                node.backgroundColor = nil
                node.masksToBounds = masksToBounds
                node.children = [clipper]
            } else if shapeRadius > 0 {
                node.cornerRadius = max(node.cornerRadius, shapeRadius)
            }
        }

        if let transition = _activeTransition(at: time) {
            node = _applyTransition(transition.0, progress: transition.1, to: node)
        }
        _lastRendered = node
        return node
    }

    /// Adds the sublayers' nodes. `CAReplicatorLayer` overrides `_renderSublayers` to draw its copies.
    func _baseRenderSublayers(at time: CFTimeInterval, sublayerMatrix: Matrix4?, into children: inout [RenderNode]) {
        let subs = (sublayers ?? []).enumerated().sorted { ($0.element.zPosition, $0.offset) < ($1.element.zPosition, $1.offset) }
        for (_, sub) in subs {
            guard var child = sub._renderNode(at: time) else { continue }
            if let m = sublayerMatrix { child.transform = child.transform.concat(m) }
            children.append(child)
        }
    }

    /// The corner radius of a rounded rect, capsule, circle or ellipse path: the smallest span of its corner curves
    /// (0 for a path without curves that turn a corner).
    private func _cornerRadius(of path: CGPath) -> CGFloat {
        var current = CGPoint.zero, start = CGPoint.zero, radius = CGFloat.infinity
        for element in path.elements {
            switch element {
            case .moveToPoint(let p): current = p; start = p
            case .addLineToPoint(let p): current = p
            case .addQuadCurveToPoint(_, let p), .addCurveToPoint(_, _, let p):
                let span = min(abs(p.x - current.x), abs(p.y - current.y))
                if span > 0.001 { radius = min(radius, span) }
                current = p
            case .closeSubpath: current = start
            }
        }
        return radius.isFinite ? radius : 0
    }

    private func _shadowPathRadius(_ path: CGPath) -> CGFloat {
        // An ellipse or rounded rect path keeps roughly its roundness in the shadow.
        let box = path.boundingBox
        let curves = path.elements.filter { if case .addCurveToPoint = $0 { return true } else { return false } }.count
        if curves >= 4 && path.elements.count <= 6 { return min(box.width, box.height) / 2 }
        return curves >= 4 ? min(min(box.width, box.height) / 2, 12) : 0
    }

    private func _contentsCrossfade(at time: CFTimeInterval, bounds: CGRect, contentsRect: CGRect) -> [RenderNode]? {
        guard let anim = animationsByKey.last(where: { ($0.1 as? CABasicAnimation)?.keyPath == "contents" })?.1 as? CABasicAnimation,
              let (p, _) = anim._progress(at: time) else { return nil }
        let from = (anim.fromValue as? CGImage) ?? (anim.isAdditive ? nil : contents as? CGImage)
        let to = (anim.toValue as? CGImage) ?? contents as? CGImage
        var out: [RenderNode] = []
        let t = Float(min(max(p, 0), 1))
        for (image, alpha) in [(from, 1 - t), (to, t)] {
            guard let image, alpha > 0.001 else { continue }
            var n = RenderNode()
            n.bounds = SIMD4(Float(bounds.minX), Float(bounds.minY), Float(bounds.width), Float(bounds.height))
            n.contents = _contentsNode(image, bounds: bounds, contentsRect: contentsRect)
            n.opacity = alpha
            out.append(n)
        }
        return out
    }

    func _contentsNode(_ image: CGImage, bounds: CGRect, contentsRect: CGRect) -> RenderNode.Contents {
        let scale = max(contentsScale, 0.01)
        let iw = CGFloat(image.width) * contentsRect.width / scale, ih = CGFloat(image.height) * contentsRect.height / scale
        let w = bounds.width, h = bounds.height
        var frame: CGRect
        switch contentsGravity {
        case .resize: frame = bounds
        case .resizeAspect, .resizeAspectFill:
            let sx = w / max(iw, 0.0001), sy = h / max(ih, 0.0001)
            let s = contentsGravity == .resizeAspect ? min(sx, sy) : max(sx, sy)
            frame = CGRect(x: bounds.minX + (w - iw * s) / 2, y: bounds.minY + (h - ih * s) / 2, width: iw * s, height: ih * s)
        default:
            // Fixed-size gravities: the image at its natural size, pinned to an edge or the center.
            let g = contentsGravity
            let x: CGFloat = [.left, .topLeft, .bottomLeft].contains(g) ? 0 : [.right, .topRight, .bottomRight].contains(g) ? w - iw : (w - iw) / 2
            // `top` means the top of the screen: geometry here is never flipped.
            let y: CGFloat = [.top, .topLeft, .topRight].contains(g) ? 0 : [.bottom, .bottomLeft, .bottomRight].contains(g) ? h - ih : (h - ih) / 2
            frame = CGRect(x: bounds.minX + x, y: bounds.minY + y, width: iw, height: ih)
        }
        let nearest = magnificationFilter == .nearest
        let texture = Texture(id: UInt64(image.identifier), version: 0, bitmap: image.bitmap, nearest: nearest)
        let uv = SIMD4(Float(contentsRect.minX), Float(contentsRect.minY), Float(contentsRect.maxX), Float(contentsRect.maxY))
        return RenderNode.Contents(texture: texture, frame: SIMD4(Float(frame.minX), Float(frame.minY), Float(frame.width), Float(frame.height)), uv: uv)
    }

    // MARK: Transitions

    private func _activeTransition(at time: CFTimeInterval) -> (CATransition, CGFloat)? {
        for (_, anim) in animationsByKey.reversed() {
            guard let t = anim as? CATransition, let (p, _) = t._progress(at: time) else { continue }
            let start = CGFloat(t.startProgress), end = CGFloat(t.endProgress)
            return (t, start + (end - start) * p)
        }
        return nil
    }

    /// The layer's node during a transition: what it showed before and what it shows now, moved, faded or
    /// flipped by the transition's type.
    private func _applyTransition(_ t: CATransition, progress p: CGFloat, to new: RenderNode) -> RenderNode {
        guard let before = t._before as? RenderNode else { return new }
        var wrapper = RenderNode()
        wrapper.transform = new.transform
        wrapper.bounds = new.bounds
        wrapper.opacity = new.opacity
        var old = before, cur = new
        old.transform = .identity; cur.transform = .identity
        old.opacity = before.opacity / max(new.opacity, 0.001)
        cur.opacity = 1
        let w = new.bounds.z, h = new.bounds.w
        let pf = Float(min(max(p, 0), 1))
        // The direction the new content comes from.
        var dx: Float = 0, dy: Float = 0
        switch t.subtype {
        case .fromLeft?: dx = -w
        case .fromTop?: dy = -h
        case .fromBottom?: dy = h
        default: dx = w
        }
        switch t.type.rawValue {
        case CATransitionType.push.rawValue:
            cur.transform = .translation(dx * (1 - pf), dy * (1 - pf))
            old.transform = .translation(-dx * pf, -dy * pf)
            wrapper.children = [old, cur]
        case CATransitionType.moveIn.rawValue:
            cur.transform = .translation(dx * (1 - pf), dy * (1 - pf))
            wrapper.children = [old, cur]
        case CATransitionType.reveal.rawValue:
            old.transform = .translation(-dx * pf, -dy * pf)
            wrapper.children = [cur, old]
        case "flip", "oglFlip", "pageCurl", "pageUnCurl", "cube":
            // A 3D turn about the vertical (left/right) or horizontal axis: the old side until halfway.
            let vertical = t.subtype == .fromTop || t.subtype == .fromBottom
                || ((t.type.rawValue == "pageCurl" || t.type.rawValue == "pageUnCurl") && t.subtype == nil)
            var sign: CGFloat = (t.subtype == .fromLeft || t.subtype == .fromTop) ? 1 : -1
            if t.subtype == nil && t.type.rawValue == "pageUnCurl" { sign = 1 }
            let angle = CGFloat.pi * CGFloat(pf) * sign
            let showOld = pf < 0.5
            let a = showOld ? angle : angle - .pi * sign
            var r = vertical ? CATransform3DMakeRotation(a, 1, 0, 0) : CATransform3DMakeRotation(a, 0, 1, 0)
            r.m34 = -1 / max(CGFloat(max(w, h)) * 2.5, 1)
            let cx = new.bounds.x + w / 2, cy = new.bounds.y + h / 2
            let m = Matrix4.translation(-cx, -cy).concat(r._matrix).concat(.translation(cx, cy))
            if showOld { old.transform = m; wrapper.children = [old] } else { cur.transform = m; wrapper.children = [cur] }
        default:
            // fade
            old.opacity *= 1 - pf
            cur.opacity = pf
            wrapper.children = [old, cur]
        }
        return wrapper
    }
}

extension CATransform3D {
    var _matrix: Matrix4 {
        Matrix4(SIMD16(Float(m11), Float(m12), Float(m13), Float(m14), Float(m21), Float(m22), Float(m23), Float(m24),
                       Float(m31), Float(m32), Float(m33), Float(m34), Float(m41), Float(m42), Float(m43), Float(m44)))
    }
}

extension CGColor {
    var _premultiplied: Color {
        let c = rgba
        return Color(straightR: Float(c.r), g: Float(c.g), b: Float(c.b), a: Float(c.a))
    }
}

// MARK: - Motion offsets

extension CALayer {
    /// Adds UIKit's motion-effect values (by layer key path, such as `position.x`, `opacity` or
    /// `transform.rotation.z`) to the presented values, on top of the model and any animations.
    func _applyingMotionOffsets(_ presented: _Presented) -> _Presented {
        var s = presented
        for (key, value) in _motionOffsets ?? [:] {
            let x = _cgScalar(value)
            switch key {
            case "position": if let p = _cgPoint(value) { s.position.x += p.x; s.position.y += p.y }
            case "position.x": if let x { s.position.x += x }
            case "position.y": if let x { s.position.y += x }
            case "opacity": if let x { s.opacity = min(1, max(0, s.opacity + Float(x))) }
            case "zPosition": if let x { s.zPosition += x }
            case "cornerRadius": if let x { s.cornerRadius = max(0, s.cornerRadius + x) }
            case "borderWidth": if let x { s.borderWidth = max(0, s.borderWidth + x) }
            case "shadowOpacity": if let x { s.shadowOpacity = min(1, max(0, s.shadowOpacity + Float(x))) }
            case "shadowRadius": if let x { s.shadowRadius = max(0, s.shadowRadius + x) }
            case "shadowOffset": if let o = _cgSize(value) { s.shadowOffset.width += o.width; s.shadowOffset.height += o.height }
            case "shadowOffset.width": if let x { s.shadowOffset.width += x }
            case "shadowOffset.height": if let x { s.shadowOffset.height += x }
            case "transform": if let t = value as? CATransform3D { s.transform = CATransform3DConcat(t, s.transform) }
            case "transform.rotation", "transform.rotation.z":
                if let x { s.transform = CATransform3DConcat(CATransform3DMakeRotation(x, 0, 0, 1), s.transform) }
            case "transform.rotation.x":
                if let x { s.transform = CATransform3DConcat(CATransform3DMakeRotation(x, 1, 0, 0), s.transform) }
            case "transform.rotation.y":
                if let x { s.transform = CATransform3DConcat(CATransform3DMakeRotation(x, 0, 1, 0), s.transform) }
            case "transform.scale":
                if let x { s.transform = CATransform3DConcat(CATransform3DMakeScale(1 + x, 1 + x, 1), s.transform) }
            case "transform.translation.x":
                if let x { s.transform = CATransform3DConcat(CATransform3DMakeTranslation(x, 0, 0), s.transform) }
            case "transform.translation.y":
                if let x { s.transform = CATransform3DConcat(CATransform3DMakeTranslation(0, x, 0), s.transform) }
            default: break
            }
        }
        return s
    }
}
