import Foundation
import CoreGraphics
import QuartzCore
import UIKitFoundationShims
import UIKitPlatform

// Motion effects and shake events, from the accelerometer (the NDK's ASensorManager; UIKitPlatform's
// MotionSensorService). The sensor runs only while the app is active: at about 60 Hz while a view on screen has
// motion effects, and about 20 Hz otherwise, for shake detection.

/// Maps the viewer's offset from the screen's center to values for a view's key paths, added to the view's
/// own values as it's drawn (the model values don't change, as on iOS).
@preconcurrency @MainActor open class UIMotionEffect: NSObject {
    public override init() { super.init() }
    public required init?(coder: NSCoder) { super.init() }

    /// Subclasses override this. `viewerOffset` runs from -1 to 1 on each axis: horizontal -1 is the viewer
    /// to the left of the screen, vertical -1 above it.
    @discardableResult open func keyPathsAndRelativeValues(forViewerOffset viewerOffset: UIOffset) -> [String : Any]? { nil }
}

/// Several motion effects applied together; values for the same key path add up.
@preconcurrency @MainActor open class UIMotionEffectGroup: UIMotionEffect {
    open var motionEffects: [UIMotionEffect]?

    open override func keyPathsAndRelativeValues(forViewerOffset viewerOffset: UIOffset) -> [String : Any]? {
        var result: [String: Any] = [:]
        for effect in motionEffects ?? [] {
            for (key, value) in effect.keyPathsAndRelativeValues(forViewerOffset: viewerOffset) ?? [:] {
                result[key] = result[key].flatMap { _MotionValues.add($0, value) } ?? value
            }
        }
        return result.isEmpty ? nil : result
    }
}

/// Moves one key path between two values as the device tilts along one axis.
@preconcurrency @MainActor open class UIInterpolatingMotionEffect: UIMotionEffect {
    public required init?(coder: NSCoder) {
        keyPath = ""
        type = .tiltAlongHorizontalAxis
        super.init(coder: coder)
    }

    public init(keyPath: String, type: UIInterpolatingMotionEffect.EffectType) {
        self.keyPath = keyPath
        self.type = type
        super.init()
    }

    public override init() {
        keyPath = ""
        type = .tiltAlongHorizontalAxis
        super.init()
    }

    open private(set) var keyPath: String
    open private(set) var type: UIInterpolatingMotionEffect.EffectType
    /// The value at offset -1 (a number, CGPoint, CGSize or NSValue of one).
    open var minimumRelativeValue: Any?
    /// The value at offset 1.
    open var maximumRelativeValue: Any?

    open override func keyPathsAndRelativeValues(forViewerOffset viewerOffset: UIOffset) -> [String : Any]? {
        guard !keyPath.isEmpty, let min = minimumRelativeValue, let max = maximumRelativeValue else { return nil }
        let offset = type == .tiltAlongHorizontalAxis ? viewerOffset.horizontal : viewerOffset.vertical
        let t = (Swift.min(1, Swift.max(-1, offset)) + 1) / 2
        guard let value = _MotionValues.interpolate(min, max, t) else { return nil }
        return [keyPath: value]
    }
}

/// Arithmetic on the values motion effects return.
enum _MotionValues {
    static func scalar(_ v: Any) -> CGFloat? {
        switch v {
        case let x as CGFloat: return x
        case let x as Double: return CGFloat(x)
        case let x as Float: return CGFloat(x)
        case let x as Int: return CGFloat(x)
        case let x as NSNumber: return CGFloat(x.doubleValue)
        default: return nil
        }
    }

    static func point(_ v: Any) -> CGPoint? {
        if let p = v as? CGPoint { return p }
        if let o = v as? UIOffset { return CGPoint(x: o.horizontal, y: o.vertical) }
        if let value = v as? NSValue, !(v is NSNumber) { return value.cgPointValue }
        return nil
    }

    static func size(_ v: Any) -> CGSize? { v as? CGSize }

    static func interpolate(_ a: Any, _ b: Any, _ t: CGFloat) -> Any? {
        if let x = scalar(a), let y = scalar(b) { return x + (y - x) * t }
        if let p = point(a), let q = point(b) { return CGPoint(x: p.x + (q.x - p.x) * t, y: p.y + (q.y - p.y) * t) }
        if let p = size(a), let q = size(b) { return CGSize(width: p.width + (q.width - p.width) * t, height: p.height + (q.height - p.height) * t) }
        return t < 0.5 ? a : b
    }

    static func add(_ a: Any, _ b: Any) -> Any? {
        if let x = scalar(a), let y = scalar(b) { return x + y }
        if let p = point(a), let q = point(b) { return CGPoint(x: p.x + q.x, y: p.y + q.y) }
        if let p = size(a), let q = size(b) { return CGSize(width: p.width + q.width, height: p.height + q.height) }
        return b
    }

    /// A view key path as the layer key path the compositor adds it to.
    static func layerKeyPath(_ key: String) -> String {
        if key.hasPrefix("layer.") { return String(key.dropFirst(6)) }
        switch key {
        case "center": return "position"
        case "center.x": return "position.x"
        case "center.y": return "position.y"
        case "alpha": return "opacity"
        default: return key
        }
    }
}

// MARK: Applying motion effects

/// Views with motion effects, and the viewer offset the accelerometer gives them.
@MainActor enum _MotionEffects {
    private static var views: [_TintDimming.WeakBox<UIView>] = []
    /// The last viewer offset (each axis -1...1).
    private(set) static var viewerOffset = UIOffset.zero

    static func set(_ effects: [UIMotionEffect], on view: UIView) {
        if effects.isEmpty, view._viewExtras == nil { return }
        view._extras.motionEffects = effects
        changed(view)
    }

    static func add(_ effect: UIMotionEffect, to view: UIView) {
        guard !(view._viewExtras?.motionEffects.contains { $0 === effect } ?? false) else { return }
        view._extras.motionEffects.append(effect)
        changed(view)
    }

    static func remove(_ effect: UIMotionEffect, from view: UIView) {
        guard let extras = view._viewExtras, extras.motionEffects.contains(where: { $0 === effect }) else { return }
        extras.motionEffects.removeAll { $0 === effect }
        changed(view)
    }

    private static func changed(_ view: UIView) {
        views.removeAll { $0.value == nil || $0.value === view }
        if view._viewExtras?.motionEffects.isEmpty == false { views.append(.init(view)) }
        apply(to: view)
        _Accelerometer.update()
    }

    /// Whether a view in a window has effects (views move in and out of windows: `windowChanged`).
    static var hasEffects: Bool { views.contains { $0.value?.window != nil } }

    /// A view with effects moved to or from a window: the sensor runs only for views on screen.
    static func windowChanged(_ view: UIView) {
        guard view._viewExtras?.motionEffects.isEmpty == false else { return }
        if view.window != nil { apply(to: view) }
        _Accelerometer.update()
    }

    /// Applies an offset to every view with effects (tests call this directly).
    static func apply(viewerOffset offset: UIOffset) {
        viewerOffset = offset
        views.removeAll { $0.value == nil }
        for box in views { if let view = box.value { apply(to: view) } }
    }

    /// Sets the layer's added values again (after a hover effect changed).
    static func refresh(_ view: UIView) { apply(to: view) }

    private static func apply(to view: UIView) {
        let effects = view._viewExtras?.motionEffects ?? []
        var values = view._viewExtras?.hoverOffsets ?? [:]
        // Reduce Motion turns parallax off, as on iOS.
        let offset = UIAccessibility.isReduceMotionEnabled ? .zero : viewerOffset
        for effect in effects {
            for (key, value) in effect.keyPathsAndRelativeValues(forViewerOffset: offset) ?? [:] {
                let layerKey = _MotionValues.layerKeyPath(key)
                values[layerKey] = values[layerKey].flatMap { _MotionValues.add($0, value) } ?? value
            }
        }
        if values.isEmpty {
            if view.layer._motionOffsets != nil { view.layer._motionOffsets = nil }
        } else {
            view.layer._motionOffsets = values
        }
    }

    // Tilt tracking: angles relative to a slowly following baseline, so the effect centers on however the
    // device is held.
    private static var baseline: (h: Double, v: Double)?
    private static var lastTime: Double = 0
    static let range = 20.0 * Double.pi / 180
    static let baselineTimeConstant = 3.0

    /// The display's rotation in quarter turns (Surface.ROTATION_*), read at most once a second.
    private static var rotation = (value: 0, time: -10.0)
    static func displayRotation(at time: Double) -> Int {
        if time - rotation.time > 1 || time < rotation.time {
            rotation = (_SystemEnvironment.service?.displayRotation() ?? 0, time)
        }
        return rotation.value
    }

    static func resetBaseline() {
        baseline = nil
        rotation.time = -10
    }

    static func sample(_ s: AccelerometerSample) {
        guard hasEffects else { return }
        // The device's axes to the screen's: x to the right, y up (Android's AccelerometerPlay remapping).
        var x = Double(s.x), y = Double(s.y)
        switch displayRotation(at: s.timestamp) & 3 {
        case 1: (x, y) = (-y, x)
        case 2: (x, y) = (-x, -y)
        case 3: (x, y) = (y, -x)
        default: break
        }
        let z = Double(s.z)
        let g = (x * x + y * y + z * z).squareRoot()
        guard g > 1 else { return }
        // Right edge down: horizontal grows; top edge toward the viewer: vertical grows.
        let h = asin(max(-1, min(1, -x / g)))
        let v = -atan2(y, z)
        let dt = baseline == nil ? 0 : max(0, min(1, s.timestamp - lastTime))
        lastTime = s.timestamp
        var base = baseline ?? (h, v)
        let k = dt / baselineTimeConstant
        base.h += (h - base.h) * k
        base.v += (v - base.v) * k
        baseline = base
        func axis(_ d: Double) -> CGFloat { CGFloat(max(-1, min(1, d / range))) }
        let offset = UIOffset(horizontal: axis(h - base.h), vertical: axis(v - base.v))
        if abs(offset.horizontal - viewerOffset.horizontal) > 0.002 || abs(offset.vertical - viewerOffset.vertical) > 0.002 {
            apply(viewerOffset: offset)
        }
    }
}

// MARK: Accelerometer

/// Runs the accelerometer while the app is active, for motion effects and shake detection.
@MainActor enum _Accelerometer {
    /// Tests set a simulated sensor here.
    static var override: (any MotionSensorService)?
    static var service: (any MotionSensorService)? { override ?? (Platforms.current as? any MotionSensorProviding)?.motionSensors }

    /// Shake detection starts once the app shows a key window.
    private(set) static var detectsShakes = false
    private static var observing = false
    private(set) static var interval: Double?

    static let effectsInterval = 1.0 / 60
    static let shakeInterval = 1.0 / 20

    static func windowBecameKey() {
        detectsShakes = true
        observe()
        update()
    }

    private static func observe() {
        guard !observing else { return }
        observing = true
        let center = NotificationCenter.default
        for name in [UIApplication.didBecomeActiveNotification, UIApplication.willResignActiveNotification,
                     UIAccessibility.reduceMotionStatusDidChangeNotification] {
            _ = center.addObserver(forName: name, object: nil, queue: nil) { note in
                let resigning = note.name == UIApplication.willResignActiveNotification
                MainActor.assumeIsolated {
                    if resigning { _ShakeDetector.shared.cancel() }
                    update(resigning: resigning)
                }
            }
        }
    }

    private static var isAppActive: Bool {
        guard let app = UIApplication._shared else { return true }
        return app.applicationState == .active
    }

    /// Starts, stops or changes the rate of the sensor for what needs it now.
    static func update(resigning: Bool = false) {
        guard let service, service.isAccelerometerAvailable else { return }
        let active = !resigning && isAppActive
        let effects = _MotionEffects.hasEffects && !UIAccessibility.isReduceMotionEnabled
        let wanted: Double? = !active ? nil : effects ? effectsInterval : detectsShakes ? shakeInterval : nil
        guard wanted != interval else { return }
        if interval == nil { _MotionEffects.resetBaseline() }
        interval = wanted
        if let wanted {
            service.setAccelerometerHandler(interval: wanted) { sample in
                MainActor.assumeIsolated { deliver(sample) }
            }
        } else {
            service.setAccelerometerHandler(interval: 0, nil)
        }
    }

    static func deliver(_ sample: AccelerometerSample) {
        _MotionEffects.sample(sample)
        if detectsShakes { _ShakeDetector.shared.sample(sample) }
    }

    /// For tests: forgets the state.
    static func _reset() {
        override?.setAccelerometerHandler(interval: 0, nil)
        interval = nil
        detectsShakes = false
        _ShakeDetector.shared.reset()
    }
}

// MARK: Shake

/// Finds shakes in the accelerometer: two or more jolts (acceleration beyond gravity above a threshold) within
/// 0.6 s begin one, and half a second without a jolt ends it. A shake sends `motionBegan` and `motionEnded`
/// with `.motionShake` to the first responder (or the key window), up the responder chain.
@MainActor final class _ShakeDetector {
    static let shared = _ShakeDetector()
    static let joltThreshold: Float = 11
    static let window = 0.6
    static let quiet = 0.5

    private var gravity: (Float, Float, Float)?
    private var jolts: [Double] = []
    private(set) var isShaking = false
    private var lastJolt: Double = 0
    private weak var responder: UIResponder?

    func reset() {
        gravity = nil
        jolts = []
        isShaking = false
        responder = nil
    }

    func sample(_ s: AccelerometerSample) {
        var g = gravity ?? (s.x, s.y, s.z)
        let a: Float = 0.8
        g = (g.0 * a + s.x * (1 - a), g.1 * a + s.y * (1 - a), g.2 * a + s.z * (1 - a))
        gravity = g
        let lx = s.x - g.0, ly = s.y - g.1, lz = s.z - g.2
        let magnitude = (lx * lx + ly * ly + lz * lz).squareRoot()
        if magnitude > Self.joltThreshold, s.timestamp - lastJolt > 0.08 {
            lastJolt = s.timestamp
            jolts.append(s.timestamp)
            jolts.removeAll { s.timestamp - $0 > Self.window }
            if !isShaking, jolts.count >= 2 { begin(at: s.timestamp) }
        } else if isShaking, s.timestamp - lastJolt > Self.quiet {
            end(at: s.timestamp)
        }
    }

    private func begin(at time: Double) {
        isShaking = true
        let target = _eventResponder()
        responder = target
        target?.motionBegan(.motionShake, with: _SubtypedEvent(type: .motion, subtype: .motionShake, timestamp: time))
    }

    private func end(at time: Double) {
        isShaking = false
        jolts = []
        let target = responder ?? _eventResponder()
        responder = nil
        target?.motionEnded(.motionShake, with: _SubtypedEvent(type: .motion, subtype: .motionShake, timestamp: time))
    }

    /// The app stopped being active mid-shake.
    func cancel() {
        guard isShaking else { return }
        isShaking = false
        jolts = []
        let target = responder ?? _eventResponder()
        responder = nil
        target?.motionCancelled(.motionShake, with: _SubtypedEvent(type: .motion, subtype: .motionShake, timestamp: ProcessInfo.processInfo.systemUptime))
    }
}

/// Shake to undo: a shake nobody handled (it reached the end of the responder chain) offers to undo or redo
/// the last change of the undo manager of the first responder (or the key window), as iOS does, unless
/// `UIApplication.applicationSupportsShakeToEdit` is off.
@MainActor enum _ShakeToEdit {
    static func chainEnded(_ motion: UIEvent.EventSubtype) {
        guard motion == .motionShake else { return }
        if let app = UIApplication._shared, !app.applicationSupportsShakeToEdit { return }
        guard let manager = _eventResponder()?.undoManager, manager.canUndo || manager.canRedo else { return }
        offer(manager)
    }

    static func alert(for manager: UndoManager) -> UIAlertController {
        let canUndo = manager.canUndo
        let title = canUndo ? manager.undoMenuItemTitle : manager.redoMenuItemTitle
        let alert = UIAlertController(title: title, message: nil, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "Cancel", style: .cancel))
        if canUndo {
            if manager.canRedo { alert.addAction(UIAlertAction(title: "Redo", style: .default) { _ in manager.redo() }) }
            alert.addAction(UIAlertAction(title: "Undo", style: .default) { _ in manager.undo() })
        } else {
            alert.addAction(UIAlertAction(title: "Redo", style: .default) { _ in manager.redo() })
        }
        return alert
    }

    private static func offer(_ manager: UndoManager) {
        guard let window = UIApplication._shared?.keyWindow, var top = window.rootViewController else { return }
        while let presented = top.presentedViewController { top = presented }
        guard !(top is UIAlertController) else { return }
        top.present(alert(for: manager), animated: true)
    }
}
