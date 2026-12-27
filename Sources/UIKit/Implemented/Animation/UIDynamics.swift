import Foundation
import CoreGraphics
import QuartzCore
import UIKitFoundationShims
import FoundationNetworking
import CoreImage
import CoreData
import CoreLocation
import CoreText
import LinkPresentation
import UniformTypeIdentifiers
import UserNotifications
import Symbols
import DeveloperToolsSupport

// UIKit Dynamics: a small rigid-body simulation stepped from a display link. Items are boxes (rotated with
// their transform) or circles (`collisionBoundsType` .ellipse, using the smaller side) in the reference
// view's coordinates. Units follow iOS: gravity of magnitude 1 is 1000 points/s², a 100×100 item of density
// 1 has a mass of 1, and a push of magnitude 1 moves that item at 100 points/s².

// MARK: - Bodies

/// The simulation's state for one item.
@MainActor final class _DynamicBody {
    let item: any UIDynamicItem
    var velocity: CGPoint = .zero
    var angularVelocity: CGFloat = 0
    var angle: CGFloat
    /// Forces (in mass·points/s²) and torques gathered this step.
    var force: CGPoint = .zero
    var torque: CGFloat = 0
    /// Set by a snap: the body follows the snap and nothing else moves it this step.
    var snapped = false
    /// Set by a velocity field: the velocity the body takes this step, whatever the forces.
    var velocityOverride: CGPoint?

    // Properties from item behaviors (the last one to set a property wins, as on iOS).
    var elasticity: CGFloat = 0
    var friction: CGFloat = 0
    var density: CGFloat = 1
    var resistance: CGFloat = 0
    var angularResistance: CGFloat = 0
    var charge: CGFloat = 0
    var isAnchored = false
    var allowsRotation = true

    init(item: any UIDynamicItem) {
        self.item = item
        let t = item.transform
        angle = atan2(t.b, t.a)
    }

    var size: CGSize { item.bounds.size }
    var isCircle: Bool { (_OptionalRequirement.probe { item.collisionBoundsType } ?? .rectangle) == .ellipse }
    var radius: CGFloat { min(size.width, size.height) / 2 }
    var mass: CGFloat { max(density, 0.0001) * max(size.width * size.height, 1) / 10000 }
    var inertia: CGFloat {
        if isCircle { return mass * radius * radius / 2 }
        return mass * (size.width * size.width + size.height * size.height) / 12
    }
    var inverseMass: CGFloat { isAnchored ? 0 : 1 / mass }
    var inverseInertia: CGFloat { isAnchored || !allowsRotation ? 0 : 1 / max(inertia, 0.0001) }

    /// The body's half-extent along unit vector `n` (its support distance from the center).
    func support(_ n: CGPoint) -> CGFloat {
        if isCircle { return radius }
        let ax = CGPoint(x: cos(angle), y: sin(angle)), ay = CGPoint(x: -sin(angle), y: cos(angle))
        return abs(_dot(ax, n)) * size.width / 2 + abs(_dot(ay, n)) * size.height / 2
    }
    /// The box's corners, in the reference view's coordinates.
    var corners: [CGPoint] {
        let c = item.center
        let ax = CGPoint(x: cos(angle), y: sin(angle)) * (size.width / 2)
        let ay = CGPoint(x: -sin(angle), y: cos(angle)) * (size.height / 2)
        return [c + ax + ay, c + ax - ay, c - ax + ay, c - ax - ay]
    }
    /// The middle of the body's points that reach furthest along `n`: a corner, or the middle of an edge
    /// that faces `n` (with how many corners that is: 1 for a corner, 2 for an edge).
    func extremePoint(_ n: CGPoint) -> (point: CGPoint, count: Int) {
        if isCircle { return (item.center + n * radius, 1) }
        let cs = corners
        let reach = cs.map { _dot($0 - item.center, n) }
        let top = reach.max() ?? 0
        let near = cs.indices.filter { reach[$0] > top - 0.75 }
        let sum = near.reduce(CGPoint.zero) { $0 + cs[$1] }
        return (sum * (1 / CGFloat(max(near.count, 1))), near.count)
    }
    /// The box's axes (two unit vectors), for separating-axis tests.
    var axes: [CGPoint] {
        [CGPoint(x: cos(angle), y: sin(angle)), CGPoint(x: -sin(angle), y: cos(angle))]
    }

    func applyImpulse(_ j: CGPoint, at r: CGPoint) {
        velocity = velocity + j * inverseMass
        angularVelocity += _cross(r, j) * inverseInertia
    }

    /// Velocity of the point at offset `r` from the center.
    func velocity(at r: CGPoint) -> CGPoint {
        velocity + CGPoint(x: -angularVelocity * r.y, y: angularVelocity * r.x)
    }
}

fileprivate func _dot(_ a: CGPoint, _ b: CGPoint) -> CGFloat { a.x * b.x + a.y * b.y }
fileprivate func _cross(_ a: CGPoint, _ b: CGPoint) -> CGFloat { a.x * b.y - a.y * b.x }
fileprivate func _length(_ a: CGPoint) -> CGFloat { (a.x * a.x + a.y * a.y).squareRoot() }
fileprivate func + (a: CGPoint, b: CGPoint) -> CGPoint { CGPoint(x: a.x + b.x, y: a.y + b.y) }
fileprivate func - (a: CGPoint, b: CGPoint) -> CGPoint { CGPoint(x: a.x - b.x, y: a.y - b.y) }
fileprivate func * (a: CGPoint, s: CGFloat) -> CGPoint { CGPoint(x: a.x * s, y: a.y * s) }
fileprivate extension CGPoint {
    var _normalized: CGPoint {
        let l = _length(self)
        return l > 1e-9 ? self * (1 / l) : CGPoint(x: 0, y: 1)
    }
    func _rotated(_ a: CGFloat) -> CGPoint { CGPoint(x: x * cos(a) - y * sin(a), y: x * sin(a) + y * cos(a)) }
}

// MARK: - Animator

/// Runs dynamic behaviors on items in `referenceView`'s coordinates, stepping while anything moves and
/// pausing (telling its delegate) once everything comes to rest.
@preconcurrency @MainActor open class UIDynamicAnimator: NSObject {
    private weak var _referenceView: UIView?
    private var _behaviors: [UIDynamicBehavior] = []
    private var _bodies: [ObjectIdentifier: _DynamicBody] = [:]
    private var _link: CADisplayLink?
    private var _lastTime: CFTimeInterval?
    private var _restFrames = 0
    private var _elapsed: TimeInterval = 0
    private var _running = false
    open weak var delegate: (any UIDynamicAnimatorDelegate)?

    public init(referenceView view: UIView) {
        super.init()
        _referenceView = view
    }
    /// Collection view layouts aren't driven by dynamics on Android: this animator has no reference view.
    public convenience init(collectionViewLayout layout: UICollectionViewLayout) {
        self.init()
    }
    public override init() { super.init() }

    open var referenceView: UIView? { _referenceView }
    open var behaviors: [UIDynamicBehavior] { _behaviors }
    open var elapsedTime: TimeInterval { _elapsed }
    open var isRunning: Bool { _running }

    open func addBehavior(_ behavior: UIDynamicBehavior) {
        guard !_behaviors.contains(where: { $0 === behavior }) else { return }
        behavior._setAnimator(self)
        _behaviors.append(behavior)
        _wake()
    }

    open func removeBehavior(_ behavior: UIDynamicBehavior) {
        guard let i = _behaviors.firstIndex(where: { $0 === behavior }) else { return }
        _behaviors.remove(at: i)
        behavior._setAnimator(nil)
        _pruneBodies()
        if _behaviors.isEmpty {
            if _running { _pause() }
        } else {
            _wake()
        }
    }

    open func removeAllBehaviors() {
        let all = _behaviors
        _behaviors = []
        for b in all { b._setAnimator(nil) }
        _bodies = [:]
        if _running { _pause() }
    }

    @discardableResult open func items(in rect: CGRect) -> [any UIDynamicItem] {
        _bodies.values.map(\.item).filter { item in
            let s = item.bounds.size
            return CGRect(x: item.center.x - s.width / 2, y: item.center.y - s.height / 2, width: s.width, height: s.height).intersects(rect)
        }
    }

    @discardableResult open func layoutAttributesForCell(at indexPath: IndexPath) -> UICollectionViewLayoutAttributes? { nil }
    @discardableResult open func layoutAttributesForDecorationView(ofKind decorationViewKind: String, at indexPath: IndexPath) -> UICollectionViewLayoutAttributes? { nil }
    @discardableResult open func layoutAttributesForSupplementaryView(ofKind kind: String, at indexPath: IndexPath) -> UICollectionViewLayoutAttributes? { nil }

    /// Takes the item's center and transform as changed from outside (a drag) into the simulation.
    open func updateItem(usingCurrentState item: any UIDynamicItem) {
        if let body = _bodies[ObjectIdentifier(item)] {
            let t = item.transform
            body.angle = atan2(t.b, t.a)
        }
        _wake()
    }

    // MARK: Internals

    func _body(_ item: any UIDynamicItem) -> _DynamicBody {
        let id = ObjectIdentifier(item)
        if let b = _bodies[id] { return b }
        let b = _DynamicBody(item: item)
        _bodies[id] = b
        return b
    }

    private var _allBehaviors: [UIDynamicBehavior] {
        var out: [UIDynamicBehavior] = []
        func walk(_ b: UIDynamicBehavior) {
            out.append(b)
            for c in b.childBehaviors { walk(c) }
        }
        for b in _behaviors { walk(b) }
        return out
    }

    func _pruneBodies() {
        var used = Set<ObjectIdentifier>()
        for b in _allBehaviors { for item in b._items { used.insert(ObjectIdentifier(item)) } }
        _bodies = _bodies.filter { used.contains($0.key) }
    }

    /// Something changed: step again (telling the delegate if it was paused).
    func _wake() {
        _restFrames = 0
        guard !_running, !_behaviors.isEmpty else { return }
        _running = true
        _lastTime = nil
        delegate?.dynamicAnimatorWillResume(self)
        let link = CADisplayLink { [weak self] link in
            guard let self else { link.invalidate(); return }
            self._frame(link.timestamp)
        }
        link.add(to: .main, forMode: .common)
        _link = link
    }

    private func _pause() {
        _link?.invalidate()
        _link = nil
        _running = false
        delegate?.dynamicAnimatorDidPause(self)
    }

    private func _frame(_ now: CFTimeInterval) {
        // As on iOS, the first frame after the animator starts runs a single 1/120 s substep (measured: a body
        // at rest under a constant acceleration a reports a velocity of a/120 after it, then a/120 + a/60
        // after each further frame).
        let first = _lastTime == nil
        let dt = _lastTime.map { min(max(now - $0, 0), 0.05) } ?? 1.0 / 60
        _lastTime = now
        _step(dt, substeps: first ? 1 : nil)
    }

    /// Advances the simulation by `dt` seconds, in substeps of 1/120 s as on iOS (or `substeps` of them).
    public func _step(_ dt: TimeInterval) { _step(dt, substeps: nil) }

    func _step(_ dt: TimeInterval, substeps: Int?) {
        // A frame's dt comes from subtracting timestamps, so a 1/60 s frame can be a hair longer (2.0000000001
        // substeps): round up only past a small tolerance, or that frame would take 3 shorter substeps and the
        // simulation would drift from iOS's.
        let steps = substeps ?? max(1, Int((dt * 120 - 1e-6).rounded(.up)))
        let h = substeps != nil ? 1.0 / 120 : dt / Double(steps)
        for _ in 0..<steps { _substep(CGFloat(h)) }
        _elapsed += dt
        // Write the results back to the items.
        var moving = false
        for body in _bodies.values {
            if _length(body.velocity) > 1 || abs(body.angularVelocity) > 0.02 { moving = true }
        }
        for b in _allBehaviors { b.action?() }
        if moving || _allBehaviors.contains(where: { $0._keepsRunning }) {
            _restFrames = 0
        } else {
            _restFrames += 1
            if _restFrames > 20 { _pause() }
        }
    }

    private func _substep(_ dt: CGFloat) {
        let behaviors = _allBehaviors
        // Item properties first, so forces and collisions see them.
        for b in behaviors { (b as? UIDynamicItemBehavior)?._applyProperties(self) }
        for body in _bodies.values { body.force = .zero; body.torque = 0; body.snapped = false; body.velocityOverride = nil }
        for b in behaviors { b._applyForces(self, dt) }
        // Integrate velocities, then damp them as iOS does: v = (v + a·dt) / (1 + resistance·dt).
        for body in _bodies.values where !body.isAnchored && !body.snapped {
            body.velocity = body.velocity + body.force * (dt / body.mass)
            body.angularVelocity += body.torque * dt / max(body.inertia, 0.0001)
            if body.resistance > 0 { body.velocity = body.velocity * (1 / (1 + body.resistance * dt)) }
            if body.angularResistance > 0 { body.angularVelocity /= 1 + body.angularResistance * dt }
            if let v = body.velocityOverride { body.velocity = v }
            if !body.allowsRotation { body.angularVelocity = 0 }
        }
        // Constraints (attachments) and contacts, a few iterations.
        for _ in 0..<4 {
            for b in behaviors { b._solveVelocities(self, dt) }
        }
        // Integrate positions.
        for body in _bodies.values where !body.isAnchored {
            var c = body.item.center
            c = c + body.velocity * dt
            body.item.center = c
            if body.allowsRotation && body.angularVelocity != 0 {
                body.angle += body.angularVelocity * dt
            }
        }
        for _ in 0..<2 {
            for b in behaviors { b._solvePositions(self) }
        }
        for body in _bodies.values where body.allowsRotation && !body.isAnchored {
            let t = body.item.transform
            if abs(atan2(t.b, t.a) - body.angle) > 1e-6 { body.item.transform = CGAffineTransform(rotationAngle: body.angle) }
        }
        for b in behaviors { (b as? UICollisionBehavior)?._reportContacts(self) }
    }

    // MARK: @generated stubs begin UIDynamicAnimator
    // MARK: @generated stubs end UIDynamicAnimator
}

// MARK: - Behaviors

/// The base behavior: groups child behaviors and runs `action` every step.
@preconcurrency @MainActor open class UIDynamicBehavior: NSObject {
    private var _children: [UIDynamicBehavior] = []
    private weak var _animator: UIDynamicAnimator?
    weak var _parent: UIDynamicBehavior?
    open var action: (() -> Void)?

    public override init() { super.init() }

    open var childBehaviors: [UIDynamicBehavior] { _children }
    open var dynamicAnimator: UIDynamicAnimator? { _animator ?? _parent?.dynamicAnimator }

    open func addChildBehavior(_ behavior: UIDynamicBehavior) {
        guard !_children.contains(where: { $0 === behavior }) else { return }
        _children.append(behavior)
        behavior._parent = self
        if let a = dynamicAnimator { behavior.willMove(to: a) }
        dynamicAnimator?._wake()
    }

    open func removeChildBehavior(_ behavior: UIDynamicBehavior) {
        _children.removeAll { $0 === behavior }
        if behavior._parent === self {
            if dynamicAnimator != nil { behavior.willMove(to: nil) }
            behavior._parent = nil
        }
    }

    open func willMove(to dynamicAnimator: UIDynamicAnimator?) {}

    func _setAnimator(_ animator: UIDynamicAnimator?) {
        willMove(to: animator)
        for c in _children { c.willMove(to: animator) }
        _animator = animator
    }

    // Overridden by the concrete behaviors.
    var _items: [any UIDynamicItem] { [] }
    var _keepsRunning: Bool { false }
    func _applyForces(_ animator: UIDynamicAnimator, _ dt: CGFloat) {}
    func _solveVelocities(_ animator: UIDynamicAnimator, _ dt: CGFloat) {}
    func _solvePositions(_ animator: UIDynamicAnimator) {}

    func _changed() { dynamicAnimator?._wake() }
    /// An item left the behavior: the animator forgets it (and lets go of it) if no behavior has it now.
    func _removed() { dynamicAnimator?._pruneBodies() }

    // MARK: @generated stubs begin UIDynamicBehavior
    // MARK: @generated stubs end UIDynamicBehavior
}

/// Pulls its items in a direction; magnitude 1 is 1000 points/s².
@preconcurrency @MainActor open class UIGravityBehavior: UIDynamicBehavior {
    private var _list: [any UIDynamicItem] = []
    open var gravityDirection = CGVector(dx: 0, dy: 1) { didSet { _changed() } }

    public init(items: [any UIDynamicItem]) {
        super.init()
        _list = items
    }
    public override init() { super.init() }

    open var items: [any UIDynamicItem] { _list }
    open func addItem(_ item: any UIDynamicItem) { _list.append(item); _changed() }
    open func removeItem(_ item: any UIDynamicItem) { _list.removeAll { $0 === item }; _removed() }

    open var angle: CGFloat {
        get { atan2(gravityDirection.dy, gravityDirection.dx) }
        set { setAngle(newValue, magnitude: magnitude) }
    }
    open var magnitude: CGFloat {
        get { (gravityDirection.dx * gravityDirection.dx + gravityDirection.dy * gravityDirection.dy).squareRoot() }
        set { setAngle(angle, magnitude: newValue) }
    }
    open func setAngle(_ angle: CGFloat, magnitude: CGFloat) {
        gravityDirection = CGVector(dx: cos(angle) * magnitude, dy: sin(angle) * magnitude)
    }

    override var _items: [any UIDynamicItem] { _list }
    override var _keepsRunning: Bool { false }
    override func _applyForces(_ animator: UIDynamicAnimator, _ dt: CGFloat) {
        for item in _list {
            let b = animator._body(item)
            b.force = b.force + CGPoint(x: gravityDirection.dx, y: gravityDirection.dy) * (1000 * b.mass)
        }
    }

    // MARK: @generated stubs begin UIGravityBehavior
    // MARK: @generated stubs end UIGravityBehavior
}

/// Pushes its items with a continuous force or a one-off impulse.
@preconcurrency @MainActor open class UIPushBehavior: UIDynamicBehavior {
    private var _list: [any UIDynamicItem] = []
    private var _mode: UIPushBehavior.Mode = .continuous
    private var _offsets: [ObjectIdentifier: UIOffset] = [:]
    open var pushDirection = CGVector(dx: 0, dy: 0) { didSet { _changed() } }
    open var active = true { didSet { _changed() } }

    public init(items: [any UIDynamicItem], mode: UIPushBehavior.Mode) {
        super.init()
        _list = items
        _mode = mode
    }
    public override init() { super.init() }

    open var items: [any UIDynamicItem] { _list }
    open var mode: UIPushBehavior.Mode { _mode }
    open func addItem(_ item: any UIDynamicItem) { _list.append(item); _changed() }
    open func removeItem(_ item: any UIDynamicItem) { _list.removeAll { $0 === item }; _removed() }

    open var angle: CGFloat {
        get { atan2(pushDirection.dy, pushDirection.dx) }
        set { setAngle(newValue, magnitude: magnitude) }
    }
    open var magnitude: CGFloat {
        get { (pushDirection.dx * pushDirection.dx + pushDirection.dy * pushDirection.dy).squareRoot() }
        set { setAngle(angle, magnitude: newValue) }
    }
    open func setAngle(_ angle: CGFloat, magnitude: CGFloat) {
        pushDirection = CGVector(dx: cos(angle) * magnitude, dy: sin(angle) * magnitude)
    }
    open func setTargetOffsetFromCenter(_ o: UIOffset, for item: any UIDynamicItem) { _offsets[ObjectIdentifier(item)] = o }
    @discardableResult open func targetOffsetFromCenter(for item: any UIDynamicItem) -> UIOffset { _offsets[ObjectIdentifier(item)] ?? .zero }

    override var _items: [any UIDynamicItem] { _list }
    override var _keepsRunning: Bool { active && _mode == .continuous && magnitude > 0 }
    override func _applyForces(_ animator: UIDynamicAnimator, _ dt: CGFloat) {
        guard active else { return }
        let f = CGPoint(x: pushDirection.dx, y: pushDirection.dy) * 100
        for item in _list {
            let b = animator._body(item)
            let o = targetOffsetFromCenter(for: item)
            let r = CGPoint(x: o.horizontal, y: o.vertical)
            if _mode == .continuous {
                b.force = b.force + f
                b.torque += _cross(r, f)
            } else {
                b.applyImpulse(f, at: r)
            }
        }
        // An instantaneous push acts once, then turns itself off.
        if _mode == .instantaneous { active = false }
    }

    // MARK: @generated stubs begin UIPushBehavior
    // MARK: @generated stubs end UIPushBehavior
}

/// Moves an item to a point with a damped spring and turns it upright.
@preconcurrency @MainActor open class UISnapBehavior: UIDynamicBehavior {
    private var _item: (any UIDynamicItem)?
    open var snapPoint: CGPoint = .zero { didSet { _changed() } }
    /// 0…1: how quickly oscillation dies out (0.5 by default).
    open var damping: CGFloat = 0.5

    public init(item: any UIDynamicItem, snapTo point: CGPoint) {
        super.init()
        _item = item
        snapPoint = point
    }
    public override init() { super.init() }

    override var _items: [any UIDynamicItem] { _item.map { [$0] } ?? [] }
    override func _applyForces(_ animator: UIDynamicAnimator, _ dt: CGFloat) {
        guard let item = _item else { return }
        let b = animator._body(item)
        let omega: CGFloat = 12
        let zeta = max(0.15, min(damping, 1)) * 1.1
        let d = snapPoint - item.center
        let a = d * (omega * omega) - b.velocity * (2 * zeta * omega)
        b.velocity = b.velocity + a * dt
        let alpha = -b.angle * omega * omega - b.angularVelocity * 2 * zeta * omega
        b.angularVelocity += alpha * dt
        b.snapped = true
    }

    // MARK: @generated stubs begin UISnapBehavior
    // MARK: @generated stubs end UISnapBehavior
}

/// Sets physical properties of its items, and gives them velocity.
@preconcurrency @MainActor open class UIDynamicItemBehavior: UIDynamicBehavior {
    private var _list: [any UIDynamicItem] = []
    open var elasticity: CGFloat = 0 { didSet { _set.insert("elasticity") } }
    open var friction: CGFloat = 0 { didSet { _set.insert("friction") } }
    open var density: CGFloat = 1 { didSet { _set.insert("density") } }
    open var resistance: CGFloat = 0 { didSet { _set.insert("resistance") } }
    open var angularResistance: CGFloat = 0 { didSet { _set.insert("angularResistance") } }
    open var charge: CGFloat = 0 { didSet { _set.insert("charge") } }
    open var isAnchored = false { didSet { _set.insert("isAnchored") } }
    open var allowsRotation = true { didSet { _set.insert("allowsRotation") } }
    /// The properties this behavior sets; the others are left to other item behaviors.
    private var _set: Set<String> = []

    public init(items: [any UIDynamicItem]) {
        super.init()
        _list = items
    }
    public override init() { super.init() }

    open var items: [any UIDynamicItem] { _list }
    open func addItem(_ item: any UIDynamicItem) { _list.append(item); _changed() }
    open func removeItem(_ item: any UIDynamicItem) { _list.removeAll { $0 === item }; _removed() }

    open func addLinearVelocity(_ velocity: CGPoint, for item: any UIDynamicItem) {
        guard let animator = dynamicAnimator else { return }
        let b = animator._body(item)
        b.velocity = b.velocity + velocity
        animator._wake()
    }
    @discardableResult open func linearVelocity(for item: any UIDynamicItem) -> CGPoint {
        dynamicAnimator?._body(item).velocity ?? .zero
    }
    open func addAngularVelocity(_ velocity: CGFloat, for item: any UIDynamicItem) {
        guard let animator = dynamicAnimator else { return }
        animator._body(item).angularVelocity += velocity
        animator._wake()
    }
    @discardableResult open func angularVelocity(for item: any UIDynamicItem) -> CGFloat {
        dynamicAnimator?._body(item).angularVelocity ?? 0
    }

    override var _items: [any UIDynamicItem] { _list }
    func _applyProperties(_ animator: UIDynamicAnimator) {
        for item in _list {
            let b = animator._body(item)
            if _set.contains("elasticity") { b.elasticity = elasticity }
            if _set.contains("friction") { b.friction = friction }
            if _set.contains("density") { b.density = density }
            if _set.contains("resistance") { b.resistance = resistance }
            if _set.contains("angularResistance") { b.angularResistance = angularResistance }
            if _set.contains("charge") { b.charge = charge }
            if _set.contains("isAnchored") { b.isAnchored = isAnchored }
            if _set.contains("allowsRotation") { b.allowsRotation = allowsRotation }
        }
    }

    // MARK: @generated stubs begin UIDynamicItemBehavior
    // MARK: @generated stubs end UIDynamicItemBehavior
}

// MARK: - Collisions

/// Keeps its items from overlapping each other and its boundaries, and reports contacts to its delegate.
@preconcurrency @MainActor open class UICollisionBehavior: UIDynamicBehavior {
    private var _list: [any UIDynamicItem] = []
    private struct Boundary {
        let identifier: (any NSCopying)?
        let key: String
        let path: UIBezierPath
        let segments: [(CGPoint, CGPoint)]
    }
    private var _boundaries: [Boundary] = []
    private var _boundsInsets: UIEdgeInsets?
    open var collisionMode: UICollisionBehavior.Mode = .everything
    open weak var collisionDelegate: (any UICollisionBehaviorDelegate)?
    /// Contacts in the last step: item pairs and item–boundary pairs, with the boundary's key.
    private var _contacts: Set<String> = []
    private var _newContacts: [String: (any UIDynamicItem, Any?, CGPoint)] = [:]

    public init(items: [any UIDynamicItem]) {
        super.init()
        _list = items
    }
    public override init() { super.init() }

    open var items: [any UIDynamicItem] { _list }
    open func addItem(_ item: any UIDynamicItem) { _list.append(item); _changed() }
    open func removeItem(_ item: any UIDynamicItem) { _list.removeAll { $0 === item }; _removed() }

    open var translatesReferenceBoundsIntoBoundary: Bool {
        get { _boundsInsets != nil }
        set { _boundsInsets = newValue ? .zero : nil; _changed() }
    }
    open func setTranslatesReferenceBoundsIntoBoundary(with insets: UIEdgeInsets) {
        _boundsInsets = insets
        _changed()
    }

    private static func key(_ identifier: any NSCopying) -> String { "\(identifier)" }

    open func addBoundary(withIdentifier identifier: any NSCopying, for bezierPath: UIBezierPath) {
        removeBoundary(withIdentifier: identifier)
        _boundaries.append(Boundary(identifier: identifier, key: Self.key(identifier), path: bezierPath,
                                    segments: Self.segments(of: bezierPath.cgPath)))
        _changed()
    }
    open func addBoundary(withIdentifier identifier: any NSCopying, from p1: CGPoint, to p2: CGPoint) {
        let path = UIBezierPath()
        path.move(to: p1)
        path.addLine(to: p2)
        removeBoundary(withIdentifier: identifier)
        _boundaries.append(Boundary(identifier: identifier, key: Self.key(identifier), path: path, segments: [(p1, p2)]))
        _changed()
    }
    @discardableResult open func boundary(withIdentifier identifier: any NSCopying) -> UIBezierPath? {
        _boundaries.first { $0.key == Self.key(identifier) }?.path
    }
    open var boundaryIdentifiers: [any NSCopying]? {
        let ids = _boundaries.compactMap(\.identifier)
        return ids.isEmpty ? nil : ids
    }
    open func removeBoundary(withIdentifier identifier: any NSCopying) {
        _boundaries.removeAll { $0.key == Self.key(identifier) }
    }
    open func removeAllBoundaries() { _boundaries.removeAll() }

    /// A path flattened to line segments (curves in 8 pieces).
    static func segments(of path: CGPath) -> [(CGPoint, CGPoint)] {
        var out: [(CGPoint, CGPoint)] = []
        var current = CGPoint.zero, start = CGPoint.zero
        for e in path.elements {
            switch e {
            case .moveToPoint(let p): current = p; start = p
            case .addLineToPoint(let p): out.append((current, p)); current = p
            case .addQuadCurveToPoint(let c, let p):
                var prev = current
                for i in 1...8 {
                    let t = CGFloat(i) / 8, u = 1 - t
                    let q = current * (u * u) + c * (2 * u * t) + p * (t * t)
                    out.append((prev, q)); prev = q
                }
                current = p
            case .addCurveToPoint(let c1, let c2, let p):
                var prev = current
                for i in 1...8 {
                    let t = CGFloat(i) / 8, u = 1 - t
                    let q = current * (u * u * u) + c1 * (3 * u * u * t) + c2 * (3 * u * t * t) + p * (t * t * t)
                    out.append((prev, q)); prev = q
                }
                current = p
            case .closeSubpath:
                if current != start { out.append((current, start)) }
                current = start
            }
        }
        return out
    }

    override var _items: [any UIDynamicItem] { _list }

    /// A contact: normal from `a` to `b` (or out of the boundary for `b` nil), depth, and point.
    private struct Contact {
        let a: _DynamicBody
        let b: _DynamicBody?
        let normal: CGPoint
        let depth: CGFloat
        let point: CGPoint
        let key: String
        let boundary: Any?
        /// An edge lying flat on the other side: it touches along a line, so it doesn't rock about the point.
        var flat = false
    }

    private func _contacts(_ animator: UIDynamicAnimator) -> [Contact] {
        var out: [Contact] = []
        let bodies = _list.map { animator._body($0) }
        if collisionMode.contains(.boundaries) {
            var segs: [(CGPoint, CGPoint, String, Any?)] = []
            for bd in _boundaries { for s in bd.segments { segs.append((s.0, s.1, bd.key, bd.identifier)) } }
            // The reference bounds' edges, clockwise: the inside is on each one's left-hand normal.
            var walls: [(CGPoint, CGPoint)] = []
            if let insets = _boundsInsets, let view = animator.referenceView {
                let r = view.bounds.inset(by: insets)
                let tl = CGPoint(x: r.minX, y: r.minY), tr = CGPoint(x: r.maxX, y: r.minY)
                let bl = CGPoint(x: r.minX, y: r.maxY), br = CGPoint(x: r.maxX, y: r.maxY)
                walls = [(tl, tr), (tr, br), (br, bl), (bl, tl)]
            }
            for body in bodies {
                let c = body.item.center
                // The bounds hold items in: each edge pushes inwards however far out an item has got, so a
                // fast item that crossed an edge in one step comes back instead of being pushed away.
                for (p, q) in walls {
                    let pq = q - p
                    let n = CGPoint(x: -pq.y, y: pq.x)._normalized
                    let dist = _dot(c - p, n)
                    let depth = body.support(n) - dist
                    guard depth > -0.5 else { continue }
                    let contactKey = "\(ObjectIdentifier(body.item).hashValue)|\u{0}bounds"
                    let touch = body.extremePoint(n * -1)
                    var contact = Contact(a: body, b: nil, normal: n, depth: depth, point: touch.point, key: contactKey, boundary: nil)
                    contact.flat = !body.isCircle && touch.count >= 2
                    out.append(contact)
                }
                for (p, q, key, id) in segs {
                    let pq = q - p
                    let len2 = max(_dot(pq, pq), 1e-9)
                    let t = min(max(_dot(c - p, pq) / len2, 0), 1)
                    let closest = p + pq * t
                    var n = c - closest
                    var dist = _length(n)
                    if dist < 1e-6 {
                        // On the line: push out along the segment's normal.
                        n = CGPoint(x: -pq.y, y: pq.x)._normalized
                        dist = 0
                    } else {
                        n = n * (1 / dist)
                    }
                    let depth = body.support(n) - dist
                    guard depth > -0.5 else { continue }
                    let contactKey = "\(ObjectIdentifier(body.item).hashValue)|\(key)"
                    if body.isCircle {
                        out.append(Contact(a: body, b: nil, normal: n, depth: depth, point: c - n * dist, key: contactKey, boundary: id as Any?))
                        continue
                    }
                    // A box touches with its corner that reaches furthest into the boundary (or the middle of the
                    // edge lying on it), so a tilted box tips over onto its side instead of balancing on a corner.
                    let touch = body.extremePoint(n * -1)
                    var contact = Contact(a: body, b: nil, normal: n, depth: depth, point: touch.point, key: contactKey, boundary: id as Any?)
                    contact.flat = touch.count >= 2
                    out.append(contact)
                }
            }
        }
        if collisionMode.contains(.items), bodies.count > 1 {
            for i in 0..<(bodies.count - 1) {
                for j in (i + 1)..<bodies.count {
                    let a = bodies[i], b = bodies[j]
                    let d = b.item.center - a.item.center
                    var axes: [CGPoint] = []
                    if !a.isCircle { axes += a.axes }
                    if !b.isCircle { axes += b.axes }
                    if a.isCircle || b.isCircle || axes.isEmpty { axes.append(d._normalized) }
                    var best = CGFloat.infinity, normal = CGPoint(x: 0, y: 1)
                    for axis in axes {
                        let proj = _dot(d, axis)
                        let overlap = a.support(axis) + b.support(axis) - abs(proj)
                        if overlap < best {
                            best = overlap
                            normal = proj >= 0 ? axis : axis * -1
                        }
                    }
                    guard best > -0.5 else { continue }
                    var point = a.item.center + normal * (a.support(normal) - max(best, 0) / 2)
                    var flat = false
                    if !a.isCircle || !b.isCircle {
                        // Where they touch: a circle's edge, or the corner of one box in the other's edge (between
                        // two edges that lie flat on each other), so a box landing on its corner turns.
                        let pa = a.extremePoint(normal), pb = b.extremePoint(normal * -1)
                        let byA = a.isCircle || (!b.isCircle && pa.count < pb.count)
                        let byB = b.isCircle || (!a.isCircle && pb.count < pa.count)
                        point = byA ? pa.point : byB ? pb.point : (pa.point + pb.point) * 0.5
                        flat = !a.isCircle && !b.isCircle && pa.count >= 2 && pb.count >= 2
                    }
                    let key = "\(ObjectIdentifier(a.item).hashValue)|\(ObjectIdentifier(b.item).hashValue)"
                    var contact = Contact(a: a, b: b, normal: normal, depth: best, point: point, key: key, boundary: nil)
                    contact.flat = flat
                    out.append(contact)
                }
            }
        }
        return out
    }

    override func _solveVelocities(_ animator: UIDynamicAnimator, _ dt: CGFloat) {
        for c in _contacts(animator) where c.depth > 0 {
            // The normal points from a to b; for a boundary, out of it (towards a).
            let n = c.b == nil ? c.normal * -1 : c.normal
            let ra = c.point - c.a.item.center
            let rb = c.b.map { c.point - $0.item.center } ?? .zero
            let va = c.a.velocity(at: ra)
            let vb = c.b?.velocity(at: rb) ?? .zero
            let rel = vb - va
            let vn = _dot(rel, n)
            guard vn < 0 else { continue }
            let e = max(c.a.elasticity, c.b?.elasticity ?? 0)
            let ima = c.a.inverseMass, imb = c.b?.inverseMass ?? 0
            let iia = c.a.inverseInertia, iib = c.b?.inverseInertia ?? 0
            let rna = _cross(ra, n), rnb = _cross(rb, n)
            let k = ima + imb + rna * rna * iia + rnb * rnb * iib
            guard k > 0 else { continue }
            // No bounce at walking speed, so resting contacts settle.
            let bounce = abs(vn) > 30 ? e : 0
            let j = -(1 + bounce) * vn / k
            c.a.applyImpulse(n * -j, at: ra)
            c.b?.applyImpulse(n * j, at: rb)
            if c.flat {
                // Pressed together along an edge: they don't turn against each other.
                let k = iia + iib
                if k > 0 {
                    let jw = -((c.b?.angularVelocity ?? 0) - c.a.angularVelocity) / k
                    c.a.angularVelocity -= jw * iia
                    c.b?.angularVelocity += jw * iib
                }
            }
            // Friction along the tangent, up to μ times the normal impulse.
            let mu = c.b.map { (c.a.friction * $0.friction).squareRoot() } ?? c.a.friction
            guard mu > 0 else { continue }
            let rel2 = (c.b?.velocity(at: rb) ?? .zero) - c.a.velocity(at: ra)
            var t = rel2 - n * _dot(rel2, n)
            guard _length(t) > 1e-6 else { continue }
            t = t._normalized
            let rta = _cross(ra, t), rtb = _cross(rb, t)
            let kt = ima + imb + rta * rta * iia + rtb * rtb * iib
            guard kt > 0 else { continue }
            let jt = min(max(-_dot(rel2, t) / kt, -mu * j), mu * j)
            c.a.applyImpulse(t * -jt, at: ra)
            c.b?.applyImpulse(t * jt, at: rb)
        }
    }

    override func _solvePositions(_ animator: UIDynamicAnimator) {
        // The deepest point of each touching pair moves them apart.
        var moved = Set<String>()
        for c in _contacts(animator).sorted(by: { $0.depth > $1.depth }) where c.depth > 0.1 {
            guard moved.insert(c.key).inserted else { continue }
            let ima = c.a.inverseMass, imb = c.b?.inverseMass ?? 0
            guard ima + imb > 0 else { continue }
            let push = (c.depth - 0.1) * 0.8 / (ima + imb)
            if c.b == nil {
                c.a.item.center = c.a.item.center + c.normal * (push * ima)
            } else {
                c.a.item.center = c.a.item.center - c.normal * (push * ima)
                if let b = c.b { b.item.center = b.item.center + c.normal * (push * imb) }
            }
        }
    }

    /// Tells the delegate about contacts that began or ended this step.
    func _reportContacts(_ animator: UIDynamicAnimator) {
        let contacts = _contacts(animator).filter { $0.depth > -0.5 }
        let now = Set(contacts.map(\.key))
        if let delegate = collisionDelegate {
            var told = Set<String>()
            for c in contacts where !_contacts.contains(c.key) && told.insert(c.key).inserted {
                if let b = c.b {
                    delegate.collisionBehavior(self, beganContactFor: c.a.item, with: b.item, at: c.point)
                } else {
                    delegate.collisionBehavior(self, beganContactFor: c.a.item, withBoundaryIdentifier: c.boundary as? (any NSCopying), at: c.point)
                }
            }
            for key in _contacts.subtracting(now) {
                let parts = key.split(separator: "|", maxSplits: 1).map(String.init)
                guard parts.count == 2, let a = _list.first(where: { "\(ObjectIdentifier($0).hashValue)" == parts[0] }) else { continue }
                if let b = _list.first(where: { "\(ObjectIdentifier($0).hashValue)" == parts[1] }) {
                    delegate.collisionBehavior(self, endedContactFor: a, with: b)
                } else {
                    let id = _boundaries.first { $0.key == parts[1] }?.identifier
                    delegate.collisionBehavior(self, endedContactFor: a, withBoundaryIdentifier: id)
                }
            }
        }
        _contacts = now
    }

    // MARK: @generated stubs begin UICollisionBehavior
    // MARK: @generated stubs end UICollisionBehavior
}

// MARK: - Attachments

/// Connects an item to an anchor point or to another item: rigidly, as a spring (`frequency` > 0), within a
/// range (limit), pinned at a point, fixed, or sliding along an axis.
@preconcurrency @MainActor open class UIAttachmentBehavior: UIDynamicBehavior {
    enum Kind { case distance, limit, pin, fixed, sliding(CGVector) }
    private var _item1: (any UIDynamicItem)?
    private var _item2: (any UIDynamicItem)?
    private var _offset1 = UIOffset.zero
    private var _offset2 = UIOffset.zero
    private var _kind: Kind = .distance
    private var _relativeAngle: CGFloat?
    open var anchorPoint: CGPoint = .zero { didSet { _changed() } }
    open var length: CGFloat = 0 { didSet { _changed() } }
    open var damping: CGFloat = 0
    open var frequency: CGFloat = 0
    open var frictionTorque: CGFloat = 0
    open var attachmentRange = UIFloatRange(minimum: -CGFloat.infinity, maximum: CGFloat.infinity, isInfinite: true)

    public override init() { super.init() }

    public init(item: any UIDynamicItem, offsetFromCenter offset: UIOffset, attachedToAnchor point: CGPoint) {
        super.init()
        _item1 = item
        _offset1 = offset
        anchorPoint = point
        length = _length(_attach1() - point)
    }
    public convenience init(item: any UIDynamicItem, attachedToAnchor point: CGPoint) {
        self.init(item: item, offsetFromCenter: .zero, attachedToAnchor: point)
    }
    public init(item item1: any UIDynamicItem, offsetFromCenter offset1: UIOffset, attachedTo item2: any UIDynamicItem, offsetFromCenter offset2: UIOffset) {
        super.init()
        _item1 = item1
        _item2 = item2
        _offset1 = offset1
        _offset2 = offset2
        length = _length(_attach1() - _attach2())
    }
    public convenience init(item item1: any UIDynamicItem, attachedTo item2: any UIDynamicItem) {
        self.init(item: item1, offsetFromCenter: .zero, attachedTo: item2, offsetFromCenter: .zero)
    }

    private static func make(_ item1: any UIDynamicItem, _ item2: (any UIDynamicItem)?, anchor: CGPoint, kind: Kind) -> UIAttachmentBehavior {
        let b = UIAttachmentBehavior()
        b._item1 = item1
        b._item2 = item2
        b._kind = kind
        // Attach at the anchor: offsets from each center to it (in the items' unrotated frames).
        let o1 = (anchor - item1.center)._rotated(-atan2(item1.transform.b, item1.transform.a))
        b._offset1 = UIOffset(horizontal: o1.x, vertical: o1.y)
        if let item2 {
            let o2 = (anchor - item2.center)._rotated(-atan2(item2.transform.b, item2.transform.a))
            b._offset2 = UIOffset(horizontal: o2.x, vertical: o2.y)
            b._relativeAngle = atan2(item2.transform.b, item2.transform.a) - atan2(item1.transform.b, item1.transform.a)
        }
        b.anchorPoint = anchor
        b.length = 0
        return b
    }

    @discardableResult open class func fixedAttachment(with item1: any UIDynamicItem, attachedTo item2: any UIDynamicItem, attachmentAnchor point: CGPoint) -> Self {
        unsafeDowncast(make(item1, item2, anchor: point, kind: .fixed), to: self)
    }
    @discardableResult open class func pinAttachment(with item1: any UIDynamicItem, attachedTo item2: any UIDynamicItem, attachmentAnchor point: CGPoint) -> Self {
        unsafeDowncast(make(item1, item2, anchor: point, kind: .pin), to: self)
    }
    @discardableResult open class func limitAttachment(with item1: any UIDynamicItem, offsetFromCenter offset1: UIOffset, attachedTo item2: any UIDynamicItem, offsetFromCenter offset2: UIOffset) -> Self {
        let b = UIAttachmentBehavior(item: item1, offsetFromCenter: offset1, attachedTo: item2, offsetFromCenter: offset2)
        b._kind = .limit
        return unsafeDowncast(b, to: self)
    }
    @discardableResult open class func slidingAttachment(with item1: any UIDynamicItem, attachedTo item2: any UIDynamicItem, attachmentAnchor point: CGPoint, axisOfTranslation axis: CGVector) -> Self {
        unsafeDowncast(make(item1, item2, anchor: point, kind: .sliding(axis)), to: self)
    }
    @discardableResult open class func slidingAttachment(with item: any UIDynamicItem, attachmentAnchor point: CGPoint, axisOfTranslation axis: CGVector) -> Self {
        unsafeDowncast(make(item, nil, anchor: point, kind: .sliding(axis)), to: self)
    }

    open var items: [any UIDynamicItem] { [_item1, _item2].compactMap { $0 } }
    open var attachedBehaviorType: UIAttachmentBehavior.AttachmentType { _item2 == nil ? .anchor : .items }

    override var _items: [any UIDynamicItem] { items }

    private func _attach(_ item: any UIDynamicItem, _ o: UIOffset, _ angle: CGFloat? = nil) -> CGPoint {
        let a = angle ?? atan2(item.transform.b, item.transform.a)
        return item.center + CGPoint(x: o.horizontal, y: o.vertical)._rotated(a)
    }
    private func _attach1() -> CGPoint { _item1.map { _attach($0, _offset1) } ?? anchorPoint }
    private func _attach2() -> CGPoint { _item2.map { _attach($0, _offset2) } ?? anchorPoint }

    override func _applyForces(_ animator: UIDynamicAnimator, _ dt: CGFloat) {
        // Springs act as forces; rigid attachments are constraints solved below.
        guard frequency > 0, case .distance = _kind, let item1 = _item1 else { return }
        let a = animator._body(item1)
        let b = _item2.map { animator._body($0) }
        let pa = _attach(item1, _offset1, a.angle)
        let pb = b.map { _attach($0.item, _offset2, $0.angle) } ?? anchorPoint
        let d = pb - pa
        let dist = _length(d)
        guard dist > 1e-6 else { return }
        let n = d * (1 / dist)
        let mass = b.map { 1 / max(a.inverseMass + $0.inverseMass, 1e-6) } ?? a.mass
        let omega = 2 * CGFloat.pi * frequency
        let k = mass * omega * omega
        let c = 2 * mass * omega * damping
        let ra = pa - item1.center
        let rb = b.map { pb - $0.item.center } ?? .zero
        let relV = (b?.velocity(at: rb) ?? .zero) - a.velocity(at: ra)
        let f = n * (k * (dist - length) + c * _dot(relV, n))
        a.force = a.force + f
        a.torque += _cross(ra, f)
        if let b {
            b.force = b.force - f
            b.torque -= _cross(rb, f)
        }
    }

    override func _solveVelocities(_ animator: UIDynamicAnimator, _ dt: CGFloat) {
        guard let item1 = _item1 else { return }
        if case .distance = _kind, frequency > 0 { return }
        let a = animator._body(item1)
        let b = _item2.map { animator._body($0) }
        let pa = _attach(item1, _offset1, a.angle)
        let pb = b.map { _attach($0.item, _offset2, $0.angle) } ?? anchorPoint
        let ra = pa - item1.center
        let rb = b.map { pb - $0.item.center } ?? .zero
        func constrain(_ n: CGPoint, bias: CGFloat, onlyIfApproaching: Int = 0) {
            let rel = (b?.velocity(at: rb) ?? .zero) - a.velocity(at: ra)
            let vn = _dot(rel, n)
            if onlyIfApproaching > 0, vn + bias >= 0 { return }
            if onlyIfApproaching < 0, vn + bias <= 0 { return }
            let rna = _cross(ra, n), rnb = _cross(rb, n)
            let k = a.inverseMass + (b?.inverseMass ?? 0) + rna * rna * a.inverseInertia + rnb * rnb * (b?.inverseInertia ?? 0)
            guard k > 0 else { return }
            let j = -(vn + bias) / k
            a.applyImpulse(n * -j, at: ra)
            b?.applyImpulse(n * j, at: rb)
        }
        let d = pb - pa
        let dist = _length(d)
        let n = d._normalized
        let beta: CGFloat = 0.2 / max(dt, 1e-4)
        switch _kind {
        case .distance:
            constrain(n, bias: beta * (dist - length))
        case .limit:
            let lo = max(attachmentRange.minimum, 0), hi = max(length, attachmentRange.maximum.isFinite ? attachmentRange.maximum : length)
            if dist > hi { constrain(n, bias: beta * (dist - hi), onlyIfApproaching: 1) }
            if dist < lo { constrain(n, bias: beta * (dist - lo), onlyIfApproaching: -1) }
        case .pin, .fixed:
            constrain(CGPoint(x: 1, y: 0), bias: beta * d.x)
            constrain(CGPoint(x: 0, y: 1), bias: beta * d.y)
            if case .fixed = _kind, let b, let rel = _relativeAngle {
                let err = (b.angle - a.angle) - rel
                let w = b.angularVelocity - a.angularVelocity + beta * err
                let k = a.inverseInertia + b.inverseInertia
                if k > 0 {
                    let j = -w / k
                    a.angularVelocity -= j * a.inverseInertia
                    b.angularVelocity += j * b.inverseInertia
                }
            }
        case .sliding(let axis):
            let ax = CGPoint(x: axis.dx, y: axis.dy)._normalized
            let perp = CGPoint(x: -ax.y, y: ax.x)
            constrain(perp, bias: beta * _dot(d, perp))
            if let b {
                let k = a.inverseInertia + b.inverseInertia
                if k > 0 {
                    let j = -(b.angularVelocity - a.angularVelocity) / k
                    a.angularVelocity -= j * a.inverseInertia
                    b.angularVelocity += j * b.inverseInertia
                }
            } else {
                a.angularVelocity = 0
            }
            let lo = attachmentRange.minimum, hi = attachmentRange.maximum
            let along = _dot(d, ax)
            if hi.isFinite, -along > hi { constrain(ax * -1, bias: beta * (-along - hi), onlyIfApproaching: 1) }
            if lo.isFinite, -along < lo { constrain(ax, bias: beta * (lo + along), onlyIfApproaching: 1) }
        }
        if frictionTorque > 0 {
            let limit = frictionTorque * dt
            if let b {
                let w = b.angularVelocity - a.angularVelocity
                let k = a.inverseInertia + b.inverseInertia
                if k > 0 {
                    let j = min(max(-w / k, -limit), limit)
                    a.angularVelocity -= j * a.inverseInertia
                    b.angularVelocity += j * b.inverseInertia
                }
            } else if a.inverseInertia > 0 {
                let j = min(max(-a.angularVelocity / a.inverseInertia, -limit), limit)
                a.angularVelocity += j * a.inverseInertia
            }
        }
    }

    // MARK: @generated stubs begin UIAttachmentBehavior
    // MARK: @generated stubs end UIAttachmentBehavior
}

// MARK: - Fields

/// A region of space for field behaviors: a circle, a rectangle (both centered on the origin), everything,
/// or set operations on regions.
@preconcurrency @MainActor open class UIRegion: NSObject {
    private indirect enum Shape {
        case infinite
        case radius(CGFloat)
        case size(CGSize)
        case union(Shape, Shape)
        case intersection(Shape, Shape)
        case difference(Shape, Shape)
        case inverse(Shape)

        func contains(_ p: CGPoint) -> Bool {
            switch self {
            case .infinite: return true
            case .radius(let r): return p.x * p.x + p.y * p.y <= r * r
            case .size(let s): return abs(p.x) <= s.width / 2 && abs(p.y) <= s.height / 2
            case .union(let a, let b): return a.contains(p) || b.contains(p)
            case .intersection(let a, let b): return a.contains(p) && b.contains(p)
            case .difference(let a, let b): return a.contains(p) && !b.contains(p)
            case .inverse(let a): return !a.contains(p)
            }
        }
    }
    private var _shape: Shape = .infinite

    public override init() { super.init() }
    public required init?(coder: NSCoder) { super.init() }
    public init(radius: CGFloat) { super.init(); _shape = .radius(radius) }
    public init(size: CGSize) { super.init(); _shape = .size(size) }
    private convenience init(_ shape: Shape) { self.init(); _shape = shape }

    open class var infinite: UIRegion { UIRegion() }
    @discardableResult open func contains(_ point: CGPoint) -> Bool { _shape.contains(point) }
    @discardableResult open func inverse() -> Self { unsafeDowncast(UIRegion(.inverse(_shape)), to: Self.self) }
    @discardableResult open func byUnion(with region: UIRegion) -> Self { unsafeDowncast(UIRegion(.union(_shape, region._shape)), to: Self.self) }
    @discardableResult open func byIntersection(with region: UIRegion) -> Self { unsafeDowncast(UIRegion(.intersection(_shape, region._shape)), to: Self.self) }
    @discardableResult open func byDifference(from region: UIRegion) -> Self { unsafeDowncast(UIRegion(.difference(_shape, region._shape)), to: Self.self) }

    // MARK: @generated stubs begin UIRegion
    // MARK: @generated stubs end UIRegion
}

/// A force field acting on its items inside its region: gravity (linear or radial), springs, drag,
/// velocity, vortex, noise and turbulence, electric and magnetic (on `charge`), or a custom block.
@preconcurrency @MainActor open class UIFieldBehavior: UIDynamicBehavior {
    enum Kind { case linearGravity, radialGravity, spring, drag, velocity, vortex, noise, turbulence, electric, magnetic, custom }
    private var _kind: Kind = .linearGravity
    private var _list: [any UIDynamicItem] = []
    private var _block: ((UIFieldBehavior, CGPoint, CGVector, CGFloat, CGFloat, TimeInterval) -> CGVector)?
    open var position: CGPoint = .zero
    open var region = UIRegion.infinite
    open var strength: CGFloat = 1
    /// How the field weakens with distance d from its position: by (d / 100)^-falloff. iOS's defaults: -1 for a spring
    /// (stronger with distance), 2 for radial gravity, 1 for electric and magnetic fields, 0 for the others.
    open var falloff: CGFloat = 0
    /// Distances below this count as this (iOS's default: 2⁻¹⁵ × 100 points).
    open var minimumRadius: CGFloat = 0.0030517578125
    open var direction = CGVector(dx: 0, dy: 0)
    open var smoothness: CGFloat = 0
    open var animationSpeed: CGFloat = 0

    public override init() { super.init() }

    private static func make(_ kind: Kind) -> UIFieldBehavior {
        let f = UIFieldBehavior()
        f._kind = kind
        switch kind {
        case .spring: f.falloff = -1
        case .radialGravity: f.falloff = 2
        case .electric, .magnetic: f.falloff = 1
        default: break
        }
        return f
    }
    @discardableResult open class func dragField() -> Self { unsafeDowncast(make(.drag), to: self) }
    @discardableResult open class func electricField() -> Self { unsafeDowncast(make(.electric), to: self) }
    @discardableResult open class func magneticField() -> Self { unsafeDowncast(make(.magnetic), to: self) }
    @discardableResult open class func springField() -> Self { unsafeDowncast(make(.spring), to: self) }
    @discardableResult open class func vortexField() -> Self { unsafeDowncast(make(.vortex), to: self) }
    @discardableResult open class func linearGravityField(direction: CGVector) -> Self {
        let f = make(.linearGravity)
        f.direction = direction
        return unsafeDowncast(f, to: self)
    }
    @discardableResult open class func velocityField(direction: CGVector) -> Self {
        let f = make(.velocity)
        f.direction = direction
        return unsafeDowncast(f, to: self)
    }
    @discardableResult open class func radialGravityField(position: CGPoint) -> Self {
        let f = make(.radialGravity)
        f.position = position
        return unsafeDowncast(f, to: self)
    }
    @discardableResult open class func noiseField(smoothness: CGFloat, animationSpeed speed: CGFloat) -> Self {
        let f = make(.noise)
        f.smoothness = smoothness
        f.animationSpeed = speed
        return unsafeDowncast(f, to: self)
    }
    @discardableResult open class func turbulenceField(smoothness: CGFloat, animationSpeed speed: CGFloat) -> Self {
        let f = make(.turbulence)
        f.smoothness = smoothness
        f.animationSpeed = speed
        return unsafeDowncast(f, to: self)
    }
    @discardableResult open class func field(evaluationBlock block: @escaping (UIFieldBehavior, CGPoint, CGVector, CGFloat, CGFloat, TimeInterval) -> CGVector) -> Self {
        let f = make(.custom)
        f._block = block
        return unsafeDowncast(f, to: self)
    }

    open var items: [any UIDynamicItem] { _list }
    open func addItem(_ item: any UIDynamicItem) { _list.append(item); _changed() }
    open func removeItem(_ item: any UIDynamicItem) { _list.removeAll { $0 === item }; _removed() }

    override var _items: [any UIDynamicItem] { _list }
    override var _keepsRunning: Bool { !_list.isEmpty && strength != 0 }

    /// A smooth pseudo-random value in -1…1 for a point and time.
    private func _noise(_ p: CGPoint, _ t: Double, _ seed: Double) -> CGFloat {
        let s = Double(max(1 - smoothness, 0.05)) * 0.02
        let x = Double(p.x) * s, y = Double(p.y) * s, z = t * Double(animationSpeed) + seed
        return CGFloat(sin(x * 1.7 + z) * cos(y * 1.3 - z * 0.7) + 0.5 * sin(x * 3.1 - y * 2.3 + z * 1.9)) / 1.5
    }

    // The laws below were measured on iOS (UIKit Dynamics in the simulator), with forces in mass·points/s² where an
    // item's mass is density × area / 10000, and fall = (max(d, minimumRadius) / 100)^-falloff:
    // - linear gravity: an acceleration of 100 × strength × fall along `direction`, whatever the mass;
    // - radial gravity: an acceleration of 100 × strength × fall toward the position, whatever the mass;
    // - spring: a force of 100 × strength × fall toward the position (with its default falloff of -1, strength × d);
    // - drag: a force of -strength × fall × velocity;
    // - velocity: the item takes 100 × `direction` as its velocity (strength and falloff aside);
    // - vortex: an acceleration of 100 × strength × fall / mass² around the position, clockwise on screen;
    // - electric: a force of 100 × charge × strength × fall away from the position;
    // - magnetic: a force of charge × strength × fall × (velocity.y, -velocity.x);
    // - a custom block's vector is a force of 100 times it.
    override func _applyForces(_ animator: UIDynamicAnimator, _ dt: CGFloat) {
        let time = animator.elapsedTime
        for item in _list {
            let b = animator._body(item)
            let p = item.center
            let local = p - position
            guard region.contains(local) else { continue }
            let length = _length(local)
            let toward = length > 0 ? local * (-1 / length) : .zero
            let fall = pow(max(length, minimumRadius, 1e-9) / 100, -falloff)
            var f = CGPoint.zero
            switch _kind {
            case .linearGravity:
                f = CGPoint(x: direction.dx, y: direction.dy) * (100 * strength * fall * b.mass)
            case .radialGravity:
                f = toward * (100 * strength * fall * b.mass)
            case .spring:
                f = toward * (100 * strength * fall)
            case .drag:
                f = b.velocity * (-strength * fall)
            case .velocity:
                b.velocityOverride = CGPoint(x: direction.dx, y: direction.dy) * 100
            case .vortex:
                f = CGPoint(x: toward.y, y: -toward.x) * (100 * strength * fall / max(b.mass, 0.0001))
            case .noise:
                f = CGPoint(x: _noise(p, time, 0), y: _noise(p, time, 17)) * (b.mass * strength * 1000)
            case .turbulence:
                f = CGPoint(x: _noise(p, time, 3), y: _noise(p, time, 29)) * (_length(b.velocity) * b.mass * strength)
            case .electric:
                f = toward * (-100 * b.charge * strength * fall)
            case .magnetic:
                f = CGPoint(x: b.velocity.y, y: -b.velocity.x) * (b.charge * strength * fall)
            case .custom:
                if let block = _block {
                    let v = block(self, p, CGVector(dx: b.velocity.x, dy: b.velocity.y), b.mass, b.charge, time)
                    f = CGPoint(x: v.dx, y: v.dy) * 100
                }
            }
            b.force = b.force + f
        }
    }

    // MARK: @generated stubs begin UIFieldBehavior
    // MARK: @generated stubs end UIFieldBehavior
}

// MARK: - Item groups

/// Several items moving as one rigid body: its center and transform move all of them.
@preconcurrency @MainActor open class UIDynamicItemGroup: NSObject, UIDynamicItem {
    private var _list: [any UIDynamicItem] = []
    private var _transform = CGAffineTransform.identity

    public init(items: [any UIDynamicItem]) {
        super.init()
        _list = items
    }
    public override init() { super.init() }

    open var items: [any UIDynamicItem] { _list }

    private var _frame: CGRect {
        var r = CGRect.null
        for item in _list {
            let s = item.bounds.size
            r = r.union(CGRect(x: item.center.x - s.width / 2, y: item.center.y - s.height / 2, width: s.width, height: s.height))
        }
        return r.isNull ? .zero : r
    }
    open var bounds: CGRect { CGRect(origin: .zero, size: _frame.size) }
    open var center: CGPoint {
        get { CGPoint(x: _frame.midX, y: _frame.midY) }
        set {
            let old = center
            let d = newValue - old
            for item in _list { item.center = item.center + d }
        }
    }
    open var transform: CGAffineTransform {
        get { _transform }
        set {
            // Rotates the members about the group's center by the change in angle.
            let c = center
            let delta = atan2(newValue.b, newValue.a) - atan2(_transform.b, _transform.a)
            for item in _list {
                item.center = c + (item.center - c)._rotated(delta)
                item.transform = item.transform.rotated(by: delta)
            }
            _transform = newValue
        }
    }
    open var collisionBoundsType: UIDynamicItemCollisionBoundsType { .rectangle }
    open var collisionBoundingPath: UIBezierPath { UIBezierPath(rect: bounds) }

    // MARK: @generated stubs begin UIDynamicItemGroup
    // MARK: @generated stubs end UIDynamicItemGroup
}
