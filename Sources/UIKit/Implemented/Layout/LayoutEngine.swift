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


/// Solves a view tree's constraints. The root of the tree (a window, or a view without a superview)
/// owns one; `update()` diffs the constraints the tree wants against those in the solver and changes
/// only what differs, so changing a constraint's constant replaces just that constraint.
///
/// Every view or guide that takes part (an *item*) has four variables: the origin of its alignment rect
/// in its superview's (a guide: its owning view's) coordinates, and its size. A constraint is expressed
/// in its items' nearest common ancestor's coordinates, adding up the origins of the views in between.
/// Besides the app's constraints the engine adds, like UIKit:
/// - autoresizing-mask constraints for items that translate their mask (their frame, tracking the
///   superview's size if that is solved too), and the root's frame;
/// - content-size constraints from `intrinsicContentSize`, with the hugging and compression resistance
///   priorities;
/// - the frames of the safe area, layout margins and readable content guides.
@MainActor final class _LayoutEngine {
    typealias Variable = _Cassowary.Variable
    typealias Expression = _Cassowary.Expression

    struct Fitting {
        var size: CGSize
        var horizontal: UILayoutPriority
        var vertical: UILayoutPriority
    }

    final class Item {
        weak var object: AnyObject?
        let minX: Variable, minY: Variable, width: Variable, height: Variable

        init(_ object: AnyObject) {
            self.object = object
            let name = "\(type(of: object))"
            minX = Variable(name + ".minX")
            minY = Variable(name + ".minY")
            width = Variable(name + ".width")
            height = Variable(name + ".height")
        }

        var rect: CGRect {
            CGRect(x: _LayoutEngine.clean(minX.value), y: _LayoutEngine.clean(minY.value),
                   width: _LayoutEngine.clean(width.value), height: _LayoutEngine.clean(height.value))
        }
    }

    enum Key: Hashable {
        case user(ObjectIdentifier)
        case implicit(ObjectIdentifier, Int)
    }

    struct Signature: Equatable {
        /// The variables by identity: their numeric IDs come from a global counter that tests may race on.
        var ids: [ObjectIdentifier]
        var coefficients: [Double]
        var constant: Double
        var relation: _Cassowary.Relation
        var strength: Double
    }

    struct Wanted {
        var key: Key
        var expression: Expression
        var relation: _Cassowary.Relation
        var strength: Double
        var describe: () -> String
        /// For the app's constraints: the constant the expression subtracts (signed as below), and -1 when a
        /// right-to-left layout flips it.
        var constant: Double? = nil
        var constantSign: Double? = nil

        var signature: Signature {
            Signature(ids: expression.terms.map { ObjectIdentifier($0.0) }, coefficients: expression.terms.map(\.1),
                      constant: expression.constant, relation: relation, strength: strength)
        }
    }

    struct Entry {
        var constraint: _Cassowary.Constraint
        var signature: Signature
        var inSolver: Bool
        var order: Int
        var wanted: Wanted
    }

    private final class WeakBox { weak var object: AnyObject?; init(_ o: AnyObject) { object = o } }

    weak var root: UIView?
    let fitting: Fitting?
    private var solver = _Cassowary.Solver()
    private var items: [ObjectIdentifier: Item] = [:]
    private var entries: [Key: Entry] = [:]
    private var nextOrder = 0
    private var participants: [AnyObject] = []
    private var participantIDs = Set<ObjectIdentifier>()
    private var published: [ObjectIdentifier: WeakBox] = [:]
    /// Margins of views that preserve their superview's, from the frames being solved (see `updateMargins`).
    private var marginOverrides: [ObjectIdentifier: UIEdgeInsets] = [:]
    /// The views whose margins this pass read.
    private var marginReaders: [ObjectIdentifier: WeakBox] = [:]
    /// Widths that multi-line labels were last solved at; their heights depend on them.
    private var labelWidths: [ObjectIdentifier: CGFloat] = [:]
    /// Content sizes used in this pass (labels' baselines read them).
    private var contentSizes: [ObjectIdentifier: CGSize] = [:]
    /// The views whose baselines the app's constraints read in the last pass: their content size is in those
    /// constraints too.
    private var baselineReaders = Set<ObjectIdentifier>()
    private var retiredItems = 0
    /// The views (scroll views) whose bounds origin the constraints of the last pass depend on.
    private var crossedViews: [ObjectIdentifier: WeakBox] = [:]
    /// Whether the expression being built crossed one of them.
    private var crossed = false
    /// The last pass's constraints that scrolling changes, so that each step of a scroll needn't go through
    /// the whole tree: the app's that cross a scroll view (with their containers), and the frame guides.
    private var scrollConstraints: [(constraint: WeakBox, container: WeakBox)] = []
    private var scrollFrameGuides: [WeakBox] = []
    /// The scroll content guides the app's constraints size, on each axis: their content size comes from those
    /// constraints alone, without the pull toward the size set in code.
    private var sizedContent: [ObjectIdentifier: (horizontal: Bool, vertical: Bool)] = [:]

    init(root: UIView, fitting: Fitting? = nil) {
        self.root = root
        self.fitting = fitting
    }

    // MARK: Solving

    /// Brings the solver up to date with the tree's constraints and publishes the frames. With `onlyScrolled`,
    /// nothing but scroll views' offsets, the constants of `changedConstants`, and the constraints the engine makes
    /// from `changedItems` themselves (content size, autoresizing frame), changed since the last time.
    func update(onlyScrolled: Bool = false, changedConstants: [NSLayoutConstraint] = [], changedItems: [UIView] = []) {
        guard let root else { return }
        if !onlyScrolled || !solveScrolled(root, changedConstants: changedConstants, changedItems: changedItems) { solve(root) }
        publish(root)
        releaseParticipants()
    }

    /// The root's size for `systemLayoutSizeFitting`.
    func fittingSize() -> CGSize {
        guard let root else { return .zero }
        solve(root)
        releaseParticipants()
        guard let item = items[ObjectIdentifier(root)] else { return root.bounds.size }
        let r = root.frame(forAlignmentRect: item.rect)
        return r.size
    }

    /// The root's state owns the engine, so holding the tree's views past a pass would keep the tree
    /// alive in a cycle (root → engine → root).
    private func releaseParticipants() {
        participants = []
    }

    /// How many times an engine went through a whole tree (tests check that scrolling doesn't).
    private(set) static var fullPasses = 0

    private func solve(_ root: UIView) {
        Self.fullPasses += 1
        // A long-lived solver keeps the variables of items that left; start afresh now and then.
        if retiredItems > 512 { reset() }
        // Multi-line labels get their height from their solved width, so solve until the widths settle. Only
        // the first round goes through the tree: after it, just the labels whose width changed are measured
        // again, unless margins changed too (or a baseline reads the label's size).
        marginOverrides = [:]
        var relabeled: [UIView]? = nil
        for _ in 0..<4 {
            if let relabeled, let change = remade(relabeled, root: root) {
                solver.batch { self.change(remove: change.remove, add: change.add) }
            } else {
                marginReaders = [:]
                apply(wanted(root))
            }
            solver.updateVariables()
            let labels = updateLabelWidths(root)
            let marginsChanged = updateMargins()
            if labels.isEmpty && !marginsChanged { break }
            relabeled = marginsChanged ? nil : labels
        }
    }

    /// The engine's own constraints of `views` made again (their content size, priorities or autoresizing frame
    /// changed), as the entries to take out and those to put in; nil if more than those changes (a baseline reads
    /// a view's size). Views that took no part in the last pass have none in the solver.
    private func remade(_ views: [UIView], root: UIView) -> (remove: [(key: Key, value: Entry)], add: [Wanted])? {
        var made: [Wanted] = [], dropped: [Key] = []
        for view in views {
            let id = ObjectIdentifier(view)
            guard participantIDs.contains(id), let it = items[id], it.object === view else { continue }
            guard !baselineReaders.contains(id) else { return nil }
            let own = implicitConstraints(view, root: root)
            let keys = Set(own.map(\.key))
            for k in 0..<8 where entries[.implicit(id, k)] != nil && !keys.contains(.implicit(id, k)) { dropped.append(.implicit(id, k)) }
            made += own
        }
        return changes(made, dropping: dropped)
    }

    /// The entries to take out and the constraints to put in for `wanted` (those that differ from the solver's).
    private func changes(_ wanted: [Wanted], dropping dropped: [Key] = []) -> (remove: [(key: Key, value: Entry)], add: [Wanted]) {
        let add = wanted.filter { entries[$0.key]?.signature != $0.signature }
        let remove = (add.map(\.key) + dropped).compactMap { k in entries[k].map { (key: k, value: $0) } }
            .sorted { $0.value.order < $1.value.order }
        return (remove, add)
    }

    /// Solves again with just the constraints that scrolling changes, those whose constant changed, and those the
    /// engine makes from the changed items; false if that isn't enough.
    private func solveScrolled(_ root: UIView, changedConstants: [NSLayoutConstraint] = [], changedItems: [UIView] = []) -> Bool {
        guard !entries.isEmpty else { return false }
        let objects = published.values.compactMap(\.object)
        guard objects.count == published.count else { return false }
        var moved: [Wanted] = []
        for box in scrollFrameGuides {
            guard let guide = box.object as? UILayoutGuide, let owner = guide._owningView else { return false }
            moved += guideConstraints(guide, .scrollFrame, owner)
        }
        for (constraint, container) in scrollConstraints {
            guard let c = constraint.object as? NSLayoutConstraint, let view = container.object as? UIView,
                  let w = userConstraint(c, in: view) else { return false }
            moved.append(w)
        }
        // A changed constant shifts the constraint's expression by the difference; the rest of it stays.
        for c in changedConstants {
            let key = Key.user(ObjectIdentifier(c))
            guard !moved.contains(where: { $0.key == key }) else { continue }
            guard c.isActive, let e = entries[key], let used = e.wanted.constant else { return false }
            var constant = Double(c.constant)
            if let sign = e.wanted.constantSign { constant *= sign }
            var w = e.wanted
            w.expression.constant += used - constant
            w.constant = constant
            moved.append(w)
        }
        guard let own = remade(changedItems, root: root) else { return false }
        let other = changes(moved)
        let remove = (other.remove + own.remove).sorted { $0.value.order < $1.value.order }
        solver.batch { change(remove: remove, add: other.add + own.add) }
        solver.updateVariables()
        participants = objects
        // Labels whose width changed are measured again at it, a few rounds at most, as in a whole pass.
        for _ in 0..<3 {
            let labels = updateLabelWidths(root)
            if labels.isEmpty { return true }
            guard let again = remade(labels, root: root) else { return false }
            solver.batch { change(remove: again.remove, add: again.add) }
            solver.updateVariables()
        }
        return updateLabelWidths(root).isEmpty
    }

    private func reset() {
        solver = _Cassowary.Solver()
        items = [:]
        entries = [:]
        retiredItems = 0
    }

    /// Strength of a priority: required at 1000; below it, ten times stronger every 150 levels. The solver
    /// satisfies strengths in order (see `_Cassowary`), so any higher priority wins over any number of lower ones.
    nonisolated static func strength(_ priority: UILayoutPriority) -> Double {
        let p = Double(priority.rawValue)
        return p >= 1000 ? _Cassowary.required : pow(10, max(0, p) / 150)
    }

    /// Strength that keeps a size nothing pins down from going negative: priority 2, just above the stack views'
    /// "fit the content" preferences at 1 and below, so an empty stack inside a stack stays at zero.
    nonisolated static let ambiguityStrength = strength(UILayoutPriority(2))

    /// Strength of a content-size constraint: just short of required at 1000.
    nonisolated static func contentStrength(_ priority: UILayoutPriority) -> Double {
        strength(UILayoutPriority(min(priority.rawValue, 999.999)))
    }

    nonisolated static func clean(_ x: Double) -> CGFloat {
        guard x.isFinite else { return 0 }
        return CGFloat((x * 1_000_000).rounded() / 1_000_000)
    }

    private func apply(_ wanted: [Wanted]) {
        var keep = Set<Key>()
        var add: [Wanted] = []
        for w in wanted {
            guard !keep.contains(w.key) else { continue }
            keep.insert(w.key)
            if let e = entries[w.key], e.signature == w.signature { continue }
            add.append(w)
        }
        let changed = Set(add.map(\.key))
        let remove = entries.filter { !keep.contains($0.key) || changed.contains($0.key) }.sorted { $0.value.order < $1.value.order }
        // When most of the constraints go (a screen was pushed or popped), starting over costs less than taking
        // them out one by one.
        if remove.count > 64, remove.count * 2 > entries.count {
            solver = _Cassowary.Solver()
            entries = [:]
            retiredItems = 0
            solver.batch { for w in wanted where entries[w.key] == nil { insert(w) } }
            return
        }
        solver.batch { change(remove: remove, add: add) }
    }

    private func change(remove: [(key: Key, value: Entry)], add: [Wanted]) {
        var removedAny = false
        for (key, e) in remove {
            if e.inSolver { try? solver.removeConstraint(e.constraint); removedAny = true }
            entries[key] = nil
        }
        for w in add { insert(w) }
        // Removing constraints may make room for ones broken earlier.
        if removedAny {
            for (key, e) in entries.filter({ !$0.value.inSolver }).sorted(by: { $0.value.order < $1.value.order }) {
                if (try? solver.addConstraint(e.constraint)) != nil { entries[key]!.inSolver = true }
            }
        }
    }

    private func insert(_ w: Wanted) {
        let c = _Cassowary.Constraint(w.expression, w.relation, strength: w.strength)
        var inSolver = true
        do {
            try solver.addConstraint(c)
        } catch {
            inSolver = false
            report(w)
        }
        nextOrder += 1
        entries[w.key] = Entry(constraint: c, signature: w.signature, inSolver: inSolver, order: nextOrder, wanted: w)
    }

    /// Logs a required constraint that conflicts with the others, once, as UIKit does.
    private func report(_ w: Wanted) {
        let id: ObjectIdentifier
        switch w.key {
        case .user(let i): id = i
        case .implicit(let i, _): id = i
        }
        // Keyed by the description too: a freed constraint's identifier can be reused by a new one.
        guard fitting == nil else { return }
        let reportKey = "\(id)|" + w.describe()
        guard !_AutoLayout.reportedBroken.contains(reportKey) else { return }
        _AutoLayout.reportedBroken.insert(reportKey)
        let others = entries.values.filter(\.inSolver).sorted { $0.order < $1.order }
            .filter { e in e.constraint.expression.terms.contains { t in w.expression.terms.contains { $0.0 === t.0 } } }
            .prefix(12).map { "    \"" + $0.wanted.describe() + "\"" }
        _AutoLayout.log("Unable to simultaneously satisfy constraints.\n"
                        + "    Probably at least one of the constraints in the following list is one you don't want.\n(\n"
                        + others.joined(separator: ",\n") + (others.isEmpty ? "" : ",\n") + "    \"" + w.describe() + "\"\n)\n\n"
                        + "Will attempt to recover by breaking constraint \n" + w.describe())
    }

    // MARK: Results

    private func publish(_ root: UIView) {
        guard fitting == nil else { return }
        var current: [ObjectIdentifier: WeakBox] = [:]
        for object in participants {
            let id = ObjectIdentifier(object)
            current[id] = WeakBox(object)
            guard let item = items[id] else { continue }
            if let view = object as? UIView {
                let state = view._alState
                state.isEngineItem = true
                if view !== root, !view.translatesAutoresizingMaskIntoConstraints {
                    let frame = view.frame(forAlignmentRect: item.rect)
                    state.solvedFrame = frame
                    if !Self.approximatelyEqual(frame, view.frame) { view.superview?.setNeedsLayout() }
                } else {
                    state.solvedFrame = nil
                }
            } else if let guide = object as? UILayoutGuide {
                guide._solvedFrame = item.rect
                // Constraints on a scroll view's content guide size its content.
                if guide._system == .scrollContent, let scrollView = guide._owningView as? UIScrollView {
                    let size = item.rect.size
                    if abs(size.width - scrollView.contentSize.width) > 0.001 || abs(size.height - scrollView.contentSize.height) > 0.001 {
                        scrollView.contentSize = size
                    }
                }
            }
        }
        // Items that left this tree's layout (unless another tree has them now).
        for (id, box) in published where current[id] == nil {
            if let view = box.object as? UIView, view._alRoot === root, let state = view._alStorage {
                state.isEngineItem = false
                state.solvedFrame = nil
                state.inputFrame = nil
            } else if let guide = box.object as? UILayoutGuide, guide._owningView?._alRoot === root || guide._owningView == nil {
                guide._solvedFrame = nil
            }
        }
        published = current
        // Forget items that left; their variables stay in the solver until the next reset.
        let before = items.count
        items = items.filter { participantIDs.contains($0.key) }
        retiredItems += before - items.count
        labelWidths = labelWidths.filter { participantIDs.contains($0.key) }
    }

    static func approximatelyEqual(_ a: CGRect, _ b: CGRect) -> Bool {
        abs(a.minX - b.minX) < 0.001 && abs(a.minY - b.minY) < 0.001 && abs(a.width - b.width) < 0.001 && abs(a.height - b.height) < 0.001
    }

    // MARK: Participants

    private func item(_ object: AnyObject) -> Item {
        let id = ObjectIdentifier(object)
        if let it = items[id], it.object === object { return it }
        let it = Item(object)
        items[id] = it
        return it
    }

    /// While a constraint is read: the scroll view whose edges in it are its content's.
    private var contentEdges: UIScrollView?
    /// While a user constraint is read: whether its container lays out right to left.
    private var constraintIsRightToLeft: Bool?

    private func participate(_ object: AnyObject) {
        if participantIDs.insert(ObjectIdentifier(object)).inserted { participants.append(object) }
    }

    /// The view whose baseline a view's baseline attribute means (`forFirstBaselineLayout`, ...).
    private func baselineObject(_ object: AnyObject, _ attribute: NSLayoutConstraint.Attribute) -> AnyObject {
        guard attribute == .firstBaseline || attribute == .lastBaseline, var view = object as? UIView else { return object }
        for _ in 0..<8 {
            let next = attribute == .firstBaseline ? view.forFirstBaselineLayout : view.forLastBaselineLayout
            guard next !== view, next.isDescendant(of: view) else { break }
            view = next
        }
        return view
    }

    private func ownerView(_ object: AnyObject) -> UIView? {
        if let v = object as? UIView { return v }
        return (object as? UILayoutGuide)?._owningView
    }

    /// The scroll view whose edges a constraint between it and a view inside it means: as on iOS, the edges
    /// (and edge margins) of a scroll view, to its content, are its content area's; its size and centre are
    /// still its frame's.
    private func contentEdgeScrollView(_ c: NSLayoutConstraint, in container: UIView) -> UIScrollView? {
        guard let scrollView = container as? UIScrollView else { return nil }
        let leaves = c._first.leaves + (c._second?.leaves ?? [])
        guard leaves.contains(where: { $0.0 === scrollView && Self.isEdgeAttribute($0.1) }),
              leaves.contains(where: { leaf in ownerView(leaf.0).map { $0 !== scrollView } ?? false }) else { return nil }
        return scrollView
    }

    static func isEdgeAttribute(_ a: NSLayoutConstraint.Attribute) -> Bool {
        switch a {
        case .left, .right, .top, .bottom, .leading, .trailing,
             .leftMargin, .rightMargin, .topMargin, .bottomMargin, .leadingMargin, .trailingMargin: return true
        default: return false
        }
    }

    /// The tree's constraints, and the engine's own, in the order they go into the solver.
    private func wanted(_ root: UIView) -> [Wanted] {
        participants = []
        participantIDs = []
        contentSizes = [:]
        baselineReaders = []
        for box in crossedViews.values { (box.object as? UIView)?._alStorage?.solvedBoundsOrigin = nil }
        crossedViews = [:]
        scrollConstraints = []
        scrollFrameGuides = []
        sizedContent = [:]
        if fitting != nil { participate(root) }

        // The app's constraints (and stack views'), with the view their expression is in.
        var user: [(NSLayoutConstraint, UIView)] = []
        func collect(_ v: UIView) {
            if let state = v._alStorage {
                for c in state.constraints where c.isActive {
                    if let container = container(of: c, root: root) { user.append((c, container)) }
                }
            }
            for s in v.subviews { collect(s) }
        }
        collect(root)

        var result: [Wanted] = []
        // Implicit constraints first, so a conflicting app constraint is the one that breaks, as on iOS.
        for object in participants {
            if let view = object as? UIView { result += implicitConstraints(view, root: root) }
            else if let guide = object as? UILayoutGuide, let system = guide._system, let owner = guide._owningView {
                result += guideConstraints(guide, system, owner)
                if system == .scrollFrame { scrollFrameGuides.append(WeakBox(guide)) }
            }
        }
        for (c, container) in user {
            crossed = false
            if let w = userConstraint(c, in: container) { result.append(w) }
            if crossed { scrollConstraints.append((WeakBox(c), WeakBox(container))) }
        }
        return result
    }

    /// The nearest common ancestor of a constraint's items, making the items (and the views between them
    /// and it) participants; nil if an item isn't in this tree.
    private func container(of c: NSLayoutConstraint, root: UIView) -> UIView? {
        let leaves = (c._first.leaves + (c._second?.leaves ?? [])).map { (baselineObject($0.0, $0.1), $0.1) }
        guard !leaves.isEmpty else { return nil }
        var views: [UIView] = []
        for (object, _) in leaves {
            guard let v = ownerView(object), v === root || v.isDescendant(of: root) else { return nil }
            views.append(v)
        }
        var container = views[0]
        for v in views.dropFirst() {
            guard let common = UIView._alCommonAncestor(container, v) else { return nil }
            container = common
        }
        let contentScrollView = contentEdgeScrollView(c, in: container)
        if let contentScrollView { participate(contentScrollView.contentLayoutGuide) }
        for (object, attribute) in leaves {
            let guide: UILayoutGuide
            if let g = object as? UILayoutGuide, g._system == .scrollContent { guide = g }
            else if let contentScrollView, object === contentScrollView, Self.isEdgeAttribute(attribute) { guide = contentScrollView.contentLayoutGuide }
            else { continue }
            var sized = sizedContent[ObjectIdentifier(guide)] ?? (false, false)
            switch attribute {
            case .right, .trailing, .width, .centerX, .rightMargin, .trailingMargin, .centerXWithinMargins: sized.horizontal = true
            case .bottom, .height, .centerY, .bottomMargin, .centerYWithinMargins, .lastBaseline: sized.vertical = true
            default: continue
            }
            sizedContent[ObjectIdentifier(guide)] = sized
        }
        for (object, _) in leaves {
            participate(object)
            // The views whose origins the expression adds up: from the item's superview (a guide's
            // owning view) up to, but not including, the container.
            var p: UIView?
            if let guide = object as? UILayoutGuide, let owner = guide._owningView {
                participate(owner)
                p = owner
            } else if let view = object as? UIView, view !== container {
                p = view.superview
            }
            while let v = p, v !== container { participate(v); p = v.superview }
        }
        return container
    }

    // MARK: Expressions

    private typealias Rect = (x: Expression, y: Expression, width: Expression, height: Expression)

    /// The origin of `view`'s coordinate space in `container`'s: each view's frame origin less its bounds
    /// origin, which a scroll view's content offset moves (so content constrained to something outside the
    /// scroll view stays put as it scrolls, as on iOS).
    private func offset(_ view: UIView, in container: UIView) -> (Expression, Expression) {
        var x = Expression(), y = Expression()
        var p = view
        while p !== container {
            let it = item(p)
            let origin = p.bounds.origin
            x = x + Expression(it.minX) + Double(-origin.x)
            y = y + Expression(it.minY) + Double(-origin.y)
            if p is UIScrollView || origin != .zero {
                p._alState.solvedBoundsOrigin = origin
                crossedViews[ObjectIdentifier(p)] = WeakBox(p)
                crossed = true
            }
            guard let s = p.superview else { break }
            p = s
        }
        return (x, y)
    }

    private func rect(_ object: AnyObject, in container: UIView) -> Rect {
        let it = item(object)
        if let view = object as? UIView {
            if view === container { return (Expression(), Expression(), Expression(it.width), Expression(it.height)) }
            let (ox, oy) = view.superview.map { offset($0, in: container) } ?? (Expression(), Expression())
            return (Expression(it.minX) + ox, Expression(it.minY) + oy, Expression(it.width), Expression(it.height))
        }
        let owner = (object as? UILayoutGuide)?._owningView
        let (ox, oy) = owner.map { offset($0, in: container) } ?? (Expression(), Expression())
        return (Expression(it.minX) + ox, Expression(it.minY) + oy, Expression(it.width), Expression(it.height))
    }

    static func isDirectional(_ a: NSLayoutConstraint.Attribute) -> Bool {
        a == .leading || a == .trailing || a == .leadingMargin || a == .trailingMargin
    }

    static func axis(of a: NSLayoutConstraint.Attribute) -> NSLayoutConstraint.Axis {
        switch a {
        case .left, .right, .leading, .trailing, .width, .centerX, .leftMargin, .rightMargin, .leadingMargin,
             .trailingMargin, .centerXWithinMargins: .horizontal
        default: .vertical
        }
    }

    nonisolated static func isMarginAttribute(_ a: NSLayoutConstraint.Attribute) -> Bool {
        switch a {
        case .leftMargin, .rightMargin, .topMargin, .bottomMargin, .leadingMargin, .trailingMargin,
             .centerXWithinMargins, .centerYWithinMargins: true
        default: false
        }
    }

    private func isRightToLeft(_ object: AnyObject) -> Bool {
        ownerView(object)?._alEffectiveLayoutDirection == .rightToLeft
    }

    private func expression(_ object: AnyObject, _ attribute: NSLayoutConstraint.Attribute, in container: UIView) -> Expression? {
        let object = baselineObject(object, attribute)
        var r = rect(object, in: container)
        if let scrollView = contentEdges, object === scrollView, Self.isEdgeAttribute(attribute) {
            r = rect(scrollView.contentLayoutGuide, in: container)
        }
        let view = object as? UIView
        let m = view.flatMap { Self.isMarginAttribute(attribute) ? margins($0) : nil } ?? .zero
        let rtl = Self.isDirectional(attribute) && (constraintIsRightToLeft ?? isRightToLeft(object))
        let left = r.x, right = r.x + r.width, top = r.y, bottom = r.y + r.height
        switch attribute {
        case .left: return left
        case .right: return right
        case .top: return top
        case .bottom: return bottom
        case .width: return r.width
        case .height: return r.height
        case .centerX: return r.x + r.width * 0.5
        case .centerY: return r.y + r.height * 0.5
        case .leading: return rtl ? right : left
        case .trailing: return rtl ? left : right
        case .leftMargin: return left + Double(m.left)
        case .rightMargin: return right + Double(-m.right)
        case .topMargin: return top + Double(m.top)
        case .bottomMargin: return bottom + Double(-m.bottom)
        case .leadingMargin: return rtl ? right + Double(-m.right) : left + Double(m.left)
        case .trailingMargin: return rtl ? left + Double(m.left) : right + Double(-m.right)
        case .centerXWithinMargins: return r.x + r.width * 0.5 + Double((m.left - m.right) / 2)
        case .centerYWithinMargins: return r.y + r.height * 0.5 + Double((m.top - m.bottom) / 2)
        case .firstBaseline, .lastBaseline:
            guard let view else { return bottom }
            let (a, b) = baseline(view, first: attribute == .firstBaseline)
            return r.y + r.height * Double(a) + Double(b)
        case .notAnAttribute: return nil
        }
    }

    private func expression(_ ref: _LayoutAnchorRef, in container: UIView) -> Expression? {
        if let offset = ref.offset {
            guard let to = expression(offset.to, in: container), let from = expression(offset.from, in: container) else { return nil }
            return to - from
        }
        guard let item = ref.item else { return nil }
        return expression(item, ref.attribute, in: container)
    }

    /// A baseline as `top + a × height + b` (labels centre their text vertically; views without text
    /// have their baseline at the bottom, as on iOS).
    private func baseline(_ view: UIView, first: Bool) -> (CGFloat, CGFloat) {
        baselineReaders.insert(ObjectIdentifier(view))
        if let label = view as? UILabel, let font = label.font, !(label.text ?? "").isEmpty {
            let height = contentSizes[ObjectIdentifier(label)]?.height ?? label.intrinsicContentSize.height
            return first ? (0.5, font.ascender - height / 2) : (0.5, height / 2 + font.descender)
        }
        if let button = view as? UIButton, button.currentTitle != nil, let font = button.titleLabel?.font {
            return (0.5, font.ascender - font.lineHeight / 2)
        }
        return (1, 0)
    }

    private func userConstraint(_ c: NSLayoutConstraint, in container: UIView) -> Wanted? {
        contentEdges = contentEdgeScrollView(c, in: container)
        // As on iOS, a constraint's leading and trailing (and the sign of its constant) follow the layout
        // direction of the view that holds it, not each item's own: a left-to-right child of a right-to-left
        // view is placed from its superview's right edge.
        constraintIsRightToLeft = container._alEffectiveLayoutDirection == .rightToLeft
        defer { contentEdges = nil; constraintIsRightToLeft = nil }
        guard let lhs = expression(c._first, in: container) else { return nil }
        var rhs = Expression()
        if let second = c._second {
            guard let e = expression(second, in: container) else { return nil }
            rhs = e * Double(c.multiplier)
        }
        var constant = Double(c.constant)
        var sign = 1.0
        if Self.isDirectional(c.firstAttribute), constraintIsRightToLeft == true { constant = -constant; sign = -1 }
        let relation: _Cassowary.Relation
        switch c.relation {
        case .equal: relation = .equal
        case .lessThanOrEqual: relation = .lessThanOrEqual
        case .greaterThanOrEqual: relation = .greaterThanOrEqual
        }
        return Wanted(key: .user(ObjectIdentifier(c)), expression: (lhs - rhs + -constant).reduced, relation: relation,
                      strength: Self.strength(c.priority), describe: { [weak c] in c?.description ?? "<NSLayoutConstraint>" },
                      constant: constant, constantSign: sign)
    }

    // MARK: Implicit constraints

    private func equal(_ key: Key, _ lhs: Expression, _ rhs: Expression, _ strength: Double = _Cassowary.required,
                       _ relation: _Cassowary.Relation = .equal, _ describe: @escaping () -> String) -> Wanted {
        Wanted(key: key, expression: (lhs - rhs).reduced, relation: relation, strength: strength, describe: describe)
    }

    private func implicitConstraints(_ view: UIView, root: UIView) -> [Wanted] {
        let id = ObjectIdentifier(view)
        let it = item(view)
        var result: [Wanted] = []
        let name = { [weak view] in view.map { _LayoutDescription.item($0) } ?? "view" }
        if let fitting, view === root {
            let x = Expression(it.minX), y = Expression(it.minY)
            result.append(equal(.implicit(id, 0), x, Expression(0)) { "\(name()).minX == 0 (fitting)" })
            result.append(equal(.implicit(id, 1), y, Expression(0)) { "\(name()).minY == 0 (fitting)" })
            let w = Double(fitting.size.width), h = Double(fitting.size.height)
            result.append(equal(.implicit(id, 2), Expression(it.width), Expression(w), Self.strength(fitting.horizontal)) {
                "\(name()).width == \(w) (fitting size)" })
            result.append(equal(.implicit(id, 3), Expression(it.height), Expression(h), Self.strength(fitting.vertical)) {
                "\(name()).height == \(h) (fitting size)" })
            result += contentSizeConstraints(view, it)
        } else if view === root || view.superview == nil {
            let frame = view._alUntransformedFrame
            let f = view.alignmentRect(forFrame: frame)
            view._alState.inputFrame = (frame, .zero)
            result.append(equal(.implicit(id, 0), Expression(it.minX), Expression(Double(f.minX))) { "\(name()).minX == \(f.minX) (root)" })
            result.append(equal(.implicit(id, 1), Expression(it.minY), Expression(Double(f.minY))) { "\(name()).minY == \(f.minY) (root)" })
            result.append(equal(.implicit(id, 2), Expression(it.width), Expression(Double(f.width))) { "\(name()).width == \(f.width) (root)" })
            result.append(equal(.implicit(id, 3), Expression(it.height), Expression(Double(f.height))) { "\(name()).height == \(f.height) (root)" })
        } else if view.translatesAutoresizingMaskIntoConstraints {
            result += autoresizingConstraints(view, it)
        } else {
            result += contentSizeConstraints(view, it)
        }
        return result
    }

    /// UIKit's NSAutoresizingMaskLayoutConstraints: the view keeps its frame, and follows its superview's
    /// solved size the way its autoresizing mask says.
    private func autoresizingConstraints(_ view: UIView, _ it: Item) -> [Wanted] {
        guard let superview = view.superview else { return [] }
        let id = ObjectIdentifier(view)
        // Like UIKit's autoresizing constraints, these come from the center and bounds: a transform, such
        // as a navigation transition's slide, doesn't move what's laid out inside the view.
        let frame = view._alUntransformedFrame
        let f = view.alignmentRect(forFrame: frame)
        let s = superview.bounds.size
        view._alState.inputFrame = (frame, s)
        let mask = view.autoresizingMask
        let solvedSuperview = participantIDs.contains(ObjectIdentifier(superview)) ? item(superview) : nil
        let name = { [weak view] in view.map { _LayoutDescription.item($0) } ?? "view" }

        func axis(_ origin: Variable, _ size: Variable, _ superSize: Variable?, start: CGFloat, length: CGFloat, total: CGFloat,
                  flexibleStart: Bool, flexibleSize: Bool, flexibleEnd: Bool, keys: (Int, Int), labels: (String, String)) -> [Wanted] {
            let o = Expression(origin), l = Expression(size)
            let start = Double(start), length = Double(length), total = Double(total), end = total - start - length
            var originExpr = Expression(start), sizeExpr = Expression(length)
            if let superSize {
                let S = Expression(superSize)
                switch (flexibleStart, flexibleSize, flexibleEnd) {
                case (true, false, false):
                    originExpr = S + -(end + length)
                case (true, false, true):
                    let k = start + end > 0 ? start / (start + end) : 0.5
                    originExpr = (S + -length) * k
                case (false, true, false):
                    sizeExpr = S + -(start + end)
                case (false, true, true):
                    let k = length + end > 0 ? length / (length + end) : 1
                    sizeExpr = (S + -start) * k
                case (true, true, false):
                    let k = start + length > 0 ? start / (start + length) : 0
                    originExpr = (S + -end) * k
                    sizeExpr = (S + -end) * (1 - k)
                case (true, true, true):
                    if total > 0 {
                        originExpr = S * (start / total)
                        sizeExpr = S * (length / total)
                    } else {
                        sizeExpr = S + -(start + end)
                    }
                default:
                    break
                }
            }
            let oe = originExpr, se = sizeExpr
            return [
                equal(.implicit(id, keys.0), o, oe) { "NSAutoresizingMaskLayoutConstraint \(name()).\(labels.0) == \(oe)" },
                equal(.implicit(id, keys.1), l, se) { "NSAutoresizingMaskLayoutConstraint \(name()).\(labels.1) == \(se)" },
            ]
        }
        return axis(it.minX, it.width, solvedSuperview?.width, start: f.minX, length: f.width, total: s.width,
                    flexibleStart: mask.contains(.flexibleLeftMargin), flexibleSize: mask.contains(.flexibleWidth),
                    flexibleEnd: mask.contains(.flexibleRightMargin), keys: (0, 2), labels: ("minX", "width"))
            + axis(it.minY, it.height, solvedSuperview?.height, start: f.minY, length: f.height, total: s.height,
                   flexibleStart: mask.contains(.flexibleTopMargin), flexibleSize: mask.contains(.flexibleHeight),
                   flexibleEnd: mask.contains(.flexibleBottomMargin), keys: (1, 3), labels: ("minY", "height"))
    }

    /// Views whose height depends on their width: multi-line labels, and configured buttons (whose titles wrap).
    static func wrapsToWidth(_ view: UIView) -> Bool {
        if let label = view as? UILabel { return label.numberOfLines != 1 && label.preferredMaxLayoutWidth == 0 }
        return (view as? UIButton)?._configurationWraps ?? false
    }

    /// The content size a view asks for; multi-line labels (and wrapping buttons) report their height at their
    /// solved width.
    static func measure(_ view: UIView, labelWidth: CGFloat?) -> CGSize {
        var size = view.intrinsicContentSize
        if let width = labelWidth, size.width > width, wrapsToWidth(view) {
            size.height = view.sizeThatFits(CGSize(width: max(width, 1), height: .greatestFiniteMagnitude)).height
        }
        return size
    }

    private func contentSize(_ view: UIView) -> CGSize {
        let width = labelWidths[ObjectIdentifier(view)]
        let size = Self.measure(view, labelWidth: width)
        contentSizes[ObjectIdentifier(view)] = size
        if fitting == nil {
            let state = view._alState
            state.usedContentSize = size
            state.usedLabelWidth = width
        }
        return size
    }

    /// Content hugging (size ≤ intrinsic) and compression resistance (size ≥ intrinsic) per axis.
    private func contentSizeConstraints(_ view: UIView, _ it: Item) -> [Wanted] {
        let size = contentSize(view)
        let id = ObjectIdentifier(view)
        let name = { [weak view] in view.map { _LayoutDescription.item($0) } ?? "view" }
        var result: [Wanted] = []
        for (axis, value, variable, keys) in [(NSLayoutConstraint.Axis.horizontal, size.width, it.width, (4, 5)),
                                              (.vertical, size.height, it.height, (6, 7))] {
            let label = axis == .horizontal ? "width" : "height"
            guard value >= 0 else {
                // A size nothing pins down, such as an empty stack view's, stays at zero rather than going negative
                // to fit the rest: iOS's engine settles such a size at zero too.
                result.append(equal(.implicit(id, keys.1), Expression(variable), Expression(0), Self.ambiguityStrength, .greaterThanOrEqual) {
                    "\(name()).\(label) >= 0 (unconstrained size)" })
                continue
            }
            let hug = view.contentHuggingPriority(for: axis), resist = view.contentCompressionResistancePriority(for: axis)
            let v = Double(value)
            // Required hugging or compression resistance gives way to the app's required constraints, as on iOS
            // (a button that resists compression at 1000 still narrows to the width its edges are pinned to).
            result.append(equal(.implicit(id, keys.0), Expression(variable), Expression(v), Self.contentStrength(hug), .lessThanOrEqual) {
                "NSContentSizeLayoutConstraint \(name()).\(label) <= \(v) (hugging \(hug.rawValue))" })
            result.append(equal(.implicit(id, keys.1), Expression(variable), Expression(v), Self.contentStrength(resist), .greaterThanOrEqual) {
                "NSContentSizeLayoutConstraint \(name()).\(label) >= \(v) (compression resistance \(resist.rawValue))" })
        }
        return result
    }

    /// Widest the readable content guide gets: about 70 characters of body text, as on iOS.
    static let readableWidth: CGFloat = 672

    static func systemGuideFrame(_ system: UILayoutGuide._System, owner: UIView, width: CGFloat, height: CGFloat) -> CGRect {
        let bounds = CGRect(x: 0, y: 0, width: width, height: height)
        switch system {
        case .safeArea: return bounds.inset(by: owner.safeAreaInsets)
        case .margins: return bounds.inset(by: owner.layoutMargins)
        case .keyboard:
            let h = min(height, _KeyboardFrames.coveredHeight(of: owner))
            return CGRect(x: 0, y: height - h, width: width, height: h)
        case .readableContent:
            let m = bounds.inset(by: owner.layoutMargins)
            let w = max(0, min(m.width, readableWidth))
            return CGRect(x: m.midX - w / 2, y: m.minY, width: w, height: m.height)
        case .scrollContent:
            return CGRect(origin: .zero, size: (owner as? UIScrollView)?.contentSize ?? .zero)
        case .scrollFrame:
            return CGRect(origin: owner.bounds.origin, size: CGSize(width: width, height: height))
        }
    }

    private func guideConstraints(_ guide: UILayoutGuide, _ system: UILayoutGuide._System, _ owner: UIView) -> [Wanted] {
        let id = ObjectIdentifier(guide)
        let g = item(guide), o = item(owner)
        // Note the insets this pass reads, so only a change to them solves again.
        switch system {
        case .safeArea, .keyboard: owner._alState.usedSafeArea = owner.safeAreaInsets
        case .margins, .readableContent: _ = margins(owner)
        case .scrollContent, .scrollFrame: break
        }
        let name = guide.identifier
        if system == .keyboard {
            // Along the bottom, as tall as the keyboard covers the view (or its bottom safe area).
            let h = Double(_KeyboardFrames.coveredHeight(of: owner))
            return [
                equal(.implicit(id, 0), Expression(g.minX), Expression(0)) { "'\(name)'.minX == 0" },
                equal(.implicit(id, 2), Expression(g.width), Expression(o.width)) { "'\(name)'.width == owner.width" },
                equal(.implicit(id, 3), Expression(g.height), Expression(h)) { "'\(name)'.height == \(h)" },
                equal(.implicit(id, 1), Expression(g.minY), Expression(o.height) + -h) { "'\(name)'.minY == owner.height - \(h)" },
            ]
        }
        if system == .scrollContent {
            // The content's rectangle, from the content's origin: the scroll view's content size, unless the
            // app's constraints size it (then the solved size becomes the content size, see publish).
            let size = (owner as? UIScrollView)?.contentSize ?? .zero
            let w = Double(size.width), h = Double(size.height)
            let weak = Self.strength(UILayoutPriority(1))
            // An axis the app's constraints size takes its size from them alone: pulled toward the size set in
            // code, a view in the content with nothing sizing it could shrink below zero to keep it.
            let sized = sizedContent[id] ?? (false, false)
            var result = [
                equal(.implicit(id, 0), Expression(g.minX), Expression(0)) { "'\(name)'.minX == 0" },
                equal(.implicit(id, 1), Expression(g.minY), Expression(0)) { "'\(name)'.minY == 0" },
                equal(.implicit(id, 4), Expression(g.width), Expression(0), _Cassowary.required, .greaterThanOrEqual) { "'\(name)'.width >= 0" },
                equal(.implicit(id, 5), Expression(g.height), Expression(0), _Cassowary.required, .greaterThanOrEqual) { "'\(name)'.height >= 0" },
            ]
            if !sized.horizontal { result.append(equal(.implicit(id, 2), Expression(g.width), Expression(w), weak) { "'\(name)'.width == \(w) @1" }) }
            if !sized.vertical { result.append(equal(.implicit(id, 3), Expression(g.height), Expression(h), weak) { "'\(name)'.height == \(h) @1" }) }
            return result
        }
        if system == .scrollFrame {
            // The scroll view's frame, in its content's coordinates: where its bounds are.
            let x = Double(owner.bounds.minX), y = Double(owner.bounds.minY)
            return [
                equal(.implicit(id, 0), Expression(g.minX), Expression(x)) { "'\(name)'.minX == \(x)" },
                equal(.implicit(id, 1), Expression(g.minY), Expression(y)) { "'\(name)'.minY == \(y)" },
                equal(.implicit(id, 2), Expression(g.width), Expression(o.width)) { "'\(name)'.width == owner.width" },
                equal(.implicit(id, 3), Expression(g.height), Expression(o.height)) { "'\(name)'.height == owner.height" },
            ]
        }
        let insets = system == .safeArea ? owner.safeAreaInsets : margins(owner)
        let l = Double(insets.left), r = Double(insets.right), t = Double(insets.top), b = Double(insets.bottom)
        let innerWidth = Expression(o.width) + -(l + r)
        var result = [
            equal(.implicit(id, 1), Expression(g.minY), Expression(t)) { "'\(name)'.minY == \(t)" },
            equal(.implicit(id, 3), Expression(g.height), Expression(o.height) + -(t + b)) { "'\(name)'.height == owner.height - \(t + b)" },
        ]
        if system == .readableContent {
            let maxWidth = Double(Self.readableWidth)
            result += [
                equal(.implicit(id, 2), Expression(g.width), innerWidth, _Cassowary.required, .lessThanOrEqual) { "'\(name)'.width <= margins width" },
                equal(.implicit(id, 4), Expression(g.width), Expression(maxWidth), _Cassowary.required, .lessThanOrEqual) { "'\(name)'.width <= \(maxWidth)" },
                equal(.implicit(id, 5), Expression(g.width), innerWidth, Self.strength(UILayoutPriority(999))) { "'\(name)'.width == margins width @999" },
                equal(.implicit(id, 0), Expression(g.minX) + Expression(g.width) * 0.5, innerWidth * 0.5 + l) { "'\(name)'.centerX == margins centerX" },
            ]
        } else {
            result += [
                equal(.implicit(id, 0), Expression(g.minX), Expression(l)) { "'\(name)'.minX == \(l)" },
                equal(.implicit(id, 2), Expression(g.width), innerWidth) { "'\(name)'.width == owner.width - \(l + r)" },
            ]
        }
        return result
    }

    // MARK: Layout margins

    /// The margins the engine reads for a view: as they will be once the solved frames apply, for views whose
    /// margins depend on where they are (`preservesSuperviewLayoutMargins`).
    private func margins(_ view: UIView) -> UIEdgeInsets {
        let id = ObjectIdentifier(view)
        let m = marginOverrides[id] ?? view.layoutMargins
        view._alState.usedMargins = m
        marginReaders[id] = WeakBox(view)
        return m
    }

    /// Margins the solved frames give views that preserve their superview's margins; true if any differ from
    /// those this pass read (solve again with them).
    private func updateMargins() -> Bool {
        var changed = false
        for box in marginReaders.values {
            guard let view = box.object as? UIView, Self.marginsFollowFrames(view) else { continue }
            let solved = view._effectiveLayoutMargins(frameOf: { v in
                let id = ObjectIdentifier(v)
                guard self.participantIDs.contains(id), let it = self.items[id], it.object === v else { return v.frame }
                return v.frame(forAlignmentRect: it.rect)
            })
            let id = ObjectIdentifier(view)
            let used = marginOverrides[id] ?? view._alState.usedMargins ?? view.layoutMargins
            guard abs(solved.left - used.left) > 0.001 || abs(solved.right - used.right) > 0.001
                    || abs(solved.top - used.top) > 0.001 || abs(solved.bottom - used.bottom) > 0.001 else { continue }
            marginOverrides[id] = solved
            changed = true
        }
        return changed
    }

    /// Whether a view's margins depend on its frame: it preserves its superview's.
    static func marginsFollowFrames(_ view: UIView) -> Bool {
        view.preservesSuperviewLayoutMargins && view.superview != nil
    }

    // MARK: Multi-line labels

    /// Records the widths multi-line labels were solved at; the labels whose width changed (solve again).
    private func updateLabelWidths(_ root: UIView) -> [UIView] {
        var changed: [UIView] = []
        for object in participants {
            guard let label = object as? UIView, _LayoutEngine.wrapsToWidth(label),
                  !label.translatesAutoresizingMaskIntoConstraints || (fitting != nil && label === root),
                  let it = items[ObjectIdentifier(label)] else { continue }
            let width = max(0, _LayoutEngine.clean(it.width.value))
            let id = ObjectIdentifier(label)
            if let old = labelWidths[id], abs(old - width) < 0.5 { continue }
            labelWidths[id] = width
            changed.append(label)
        }
        return changed
    }
}
