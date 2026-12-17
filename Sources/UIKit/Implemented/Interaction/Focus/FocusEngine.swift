import Foundation
import CoreGraphics
import QuartzCore
import UIKitFoundationShims
import UIKitPlatform
import Compositor
import Rasterizer

// The focus system, as iPadOS runs it with a hardware keyboard: nothing has focus until the user presses Tab
// or an arrow key (a D-pad's arrows are the same keys on Android). Then Tab and Shift-Tab move between focus
// groups, the arrows move within the focused group, and Return, Enter, Space or the D-pad's center select the
// focused item. Programmatic updates (`setNeedsFocusUpdate()`, `requestFocusUpdate(to:)`) move focus once the
// keyboard has engaged it. Every update asks `shouldUpdateFocus(in:)` of the environments around both items,
// then calls `didUpdateFocus(in:with:)` on them, runs the coordinated animations and posts
// `UIFocusSystem.didUpdateNotification`. The focused item gets a halo, drawn over the windows.

@MainActor enum _FocusEngine {
    /// The one focus system (Android has one window scene).
    static let system = UIFocusSystem()

    private static weak var focused: AnyObject?
    /// The keyboard has moved focus since launch: programmatic updates and the halo apply.
    private(set) static var isEngaged = false
    private static weak var pendingRequest: AnyObject?
    private static var updateScheduled = false
    /// The item last focused in each group, for Tab returning to it.
    private static var lastInGroup: [String: _WeakItem] = [:]
    /// The item focused in each view controller when it last had focus, for `restoresFocusAfterTransition`.
    private static var lastInViewController: [ObjectIdentifier: (controller: _WeakItem, item: _WeakItem)] = [:]
    /// The index path last focused in each list that remembers it.
    private static var lastIndexPath: [ObjectIdentifier: IndexPath] = [:]

    final class _WeakItem {
        weak var value: AnyObject?
        init(_ value: AnyObject?) { self.value = value }
    }

    // MARK: State

    /// The focused item, while it can still be focused.
    static var focusedItem: (any UIFocusItem)? {
        guard let item = focused as? any UIFocusItem else { return nil }
        guard isFocusable(item) else {
            focused = nil
            return nil
        }
        return item
    }

    static func isFocused(_ item: AnyObject) -> Bool { focusedItem === item }

    /// Starts keyboard focus (as the first Tab or arrow key does).
    static func engage() { isEngaged = true }

    /// Forgets focus, for tests and when the app's windows go away.
    static func reset() {
        focused = nil
        isEngaged = false
        pendingRequest = nil
        lastInGroup = [:]
        lastInViewController = [:]
        lastIndexPath = [:]
    }

    // MARK: Environments

    /// The window an environment is in.
    static func window(of environment: any UIFocusEnvironment) -> UIWindow? {
        switch environment {
        case let view as UIView: return view.window
        case let controller as UIViewController: return controller.viewIfLoaded?.window
        case let presentation as UIPresentationController: return presentation.containerView?.window ?? presentation.presentedViewController.viewIfLoaded?.window
        case let guide as UIFocusGuide: return guide.owningView?.window
        default:
            if let parent = environment.parentFocusEnvironment { return window(of: parent) }
            return nil
        }
    }

    /// The environment and its parents, nearest first.
    static func ancestors(of environment: any UIFocusEnvironment) -> [any UIFocusEnvironment] {
        var result: [any UIFocusEnvironment] = []
        var current: (any UIFocusEnvironment)? = environment
        while let env = current, result.count < 512 {
            if result.contains(where: { $0 === env }) { break }
            result.append(env)
            current = env.parentFocusEnvironment
        }
        return result
    }

    static func environment(_ container: AnyObject, contains environment: any UIFocusEnvironment) -> Bool {
        ancestors(of: environment).contains { $0 === container }
    }

    /// An environment's preferred environments, with the defaults that live outside the class bodies.
    static func preferredEnvironments(of environment: any UIFocusEnvironment) -> [any UIFocusEnvironment] {
        if let window = environment as? UIWindow, environment.preferredFocusEnvironments.isEmpty {
            return window.rootViewController.map { [topController(from: $0)] } ?? []
        }
        return environment.preferredFocusEnvironments
    }

    static func topController(from root: UIViewController) -> UIViewController {
        var vc = root
        while let presented = vc.presentedViewController, presented.viewIfLoaded?.window != nil { vc = presented }
        return vc
    }

    /// Where focus may go: the key window, or the view of the frontmost presented view controller in it.
    static func searchRoot() -> UIView? {
        guard let window = UIApplication._shared?.keyWindow ?? UIApplication._shared?.windows.last(where: { !$0.isHidden }) else { return nil }
        guard let root = window.rootViewController else { return window }
        let top = topController(from: root)
        if top !== root, let view = top.viewIfLoaded, view.window === window {
            return top.presentationController?.containerView ?? view
        }
        return window
    }

    // MARK: Focusability

    /// Why an item can't be focused; empty when it can.
    static func focusabilityProblems(_ item: any UIFocusItem) -> [String] {
        var problems: [String] = []
        if !item.canBecomeFocused { problems.append("canBecomeFocused is false") }
        guard let view = item as? UIView else { return problems }
        guard view.window != nil else { return problems + ["it isn't in a window"] }
        var v: UIView? = view
        while let current = v {
            let who = current === view ? "it" : "its ancestor \(describe(current))"
            if current.isHidden { problems.append("\(who) is hidden") }
            if current.alpha < 0.01 { problems.append("\(who) is transparent (alpha \(current.alpha))") }
            if !current.isUserInteractionEnabled { problems.append("\(who) has user interaction disabled") }
            v = current.superview
        }
        if let root = searchRoot(), !view.isDescendant(of: root) {
            problems.append("it's outside the frontmost presented view controller")
        }
        if view.bounds.width <= 0 || view.bounds.height <= 0 { problems.append("it has no size") }
        return problems
    }

    static func isFocusable(_ item: any UIFocusItem) -> Bool {
        guard item.canBecomeFocused else { return false }
        guard let view = item as? UIView else { return true }
        guard view.window != nil, view.bounds.width > 0, view.bounds.height > 0 else { return false }
        var v: UIView? = view
        while let current = v {
            if current.isHidden || current.alpha < 0.01 || !current.isUserInteractionEnabled { return false }
            v = current.superview
        }
        if let root = searchRoot(), !view.isDescendant(of: root) { return false }
        return true
    }

    /// An item's frame in its window, with the window's origin (screen coordinates).
    static func frame(of item: AnyObject) -> CGRect {
        if let view = item as? UIView, let window = view.window {
            return view.convert(view.bounds, to: nil).offsetBy(dx: window.frame.minX, dy: window.frame.minY)
        }
        if let guide = item as? UIFocusGuide, let owner = guide.owningView, let window = owner.window {
            return owner.convert(guide.layoutFrame, to: nil).offsetBy(dx: window.frame.minX, dy: window.frame.minY)
        }
        if let item = item as? any UIFocusItem { return item.frame }
        return .null
    }

    /// Top to bottom, then left to right (right to left in a right-to-left layout).
    static func readingOrder(_ a: CGRect, _ b: CGRect) -> Bool {
        if abs(a.minY - b.minY) > 1 { return a.minY < b.minY }
        let rtl = UIApplication._shared?.userInterfaceLayoutDirection == .rightToLeft
        return rtl ? a.maxX > b.maxX : a.minX < b.minX
    }

    /// The focusable items (and enabled focus guides) under a view, in reading order.
    static func candidates(in root: UIView, guides: Bool = false) -> [AnyObject] {
        var result: [AnyObject] = []
        func visit(_ view: UIView) {
            if view.isHidden || view.alpha < 0.01 || !view.isUserInteractionEnabled { return }
            if view.canBecomeFocused, view.bounds.width > 0, view.bounds.height > 0 { result.append(view) }
            if guides {
                for case let guide as UIFocusGuide in view.layoutGuides where guide.isEnabled && !guide.preferredFocusEnvironments.isEmpty {
                    result.append(guide)
                }
            }
            for sub in view.subviews { visit(sub) }
        }
        visit(root)
        return result.sorted { readingOrder(frame(of: $0), frame(of: $1)) }
    }

    // MARK: Preferred focus

    /// The item a focus update from `environment` focuses: the environment itself when it can be focused,
    /// else the first preferred environment (searched depth first) that leads to one, else the first
    /// focusable item inside it in reading order.
    static func preferredItem(from environment: any UIFocusEnvironment) -> (any UIFocusItem)? {
        var trace: [String] = []
        return preferredItem(from: environment, trace: &trace)
    }

    static func preferredItem(from environment: any UIFocusEnvironment, trace: inout [String]) -> (any UIFocusItem)? {
        var visited: [AnyObject] = []
        return search(environment, depth: 0, visited: &visited, trace: &trace)
    }

    private static func search(_ env: any UIFocusEnvironment, depth: Int, visited: inout [AnyObject], trace: inout [String]) -> (any UIFocusItem)? {
        guard depth < 24, !visited.contains(where: { $0 === env }) else { return nil }
        visited.append(env)
        let indent = String(repeating: "  ", count: depth)
        if let item = env as? any UIFocusItem, isFocusable(item) {
            trace.append(indent + "\(describe(env)) can be focused")
            return item
        }
        if let guide = env as? UIFocusGuide {
            for p in guide.preferredFocusEnvironments {
                if let found = search(p, depth: depth + 1, visited: &visited, trace: &trace) { return found }
            }
            return nil
        }
        // A list's remembered or preferred row.
        if let found = listPreferredItem(env) {
            trace.append(indent + "\(describe(env)) prefers \(describe(found))")
            return found
        }
        let preferred = preferredEnvironments(of: env)
        if !preferred.isEmpty { trace.append(indent + "\(describe(env)) prefers \(preferred.map(describe).joined(separator: ", "))") }
        for p in preferred where p !== env {
            if let found = search(p, depth: depth + 1, visited: &visited, trace: &trace) { return found }
        }
        let view: UIView? = switch env {
        case let v as UIView: v
        case let c as UIViewController: c.viewIfLoaded
        case let p as UIPresentationController: p.presentedViewController.viewIfLoaded
        default: nil
        }
        guard let view, view.window != nil else { return nil }
        let first = candidates(in: view).lazy.compactMap { $0 as? any UIFocusItem }.first(where: isFocusable)
        if let first { trace.append(indent + "first focusable item in \(describe(env)): \(describe(first))") }
        return first
    }

    /// A table or collection view's row to focus first: the remembered one, or the delegate's preference.
    private static func listPreferredItem(_ env: any UIFocusEnvironment) -> (any UIFocusItem)? {
        if let table = env as? UITableView {
            if table.remembersLastFocusedIndexPath, let ip = lastIndexPath[ObjectIdentifier(table)],
               let cell = table.cellForRow(at: ip), isFocusable(cell) { return cell }
            if let ip = table._delegate?.indexPathForPreferredFocusedView(in: table), let cell = table.cellForRow(at: ip), isFocusable(cell) { return cell }
        }
        if let grid = env as? UICollectionView {
            if grid.remembersLastFocusedIndexPath, let ip = lastIndexPath[ObjectIdentifier(grid)],
               let cell = grid.cellForItem(at: ip), isFocusable(cell) { return cell }
            if let ip = grid._delegate?.indexPathForPreferredFocusedView(in: grid), let cell = grid.cellForItem(at: ip), isFocusable(cell) { return cell }
        }
        return nil
    }

    // MARK: Groups

    /// The group an item belongs to: the nearest environment with a `focusGroupIdentifier`, else its
    /// nearest scroll view (iPadOS makes each scroll view a group), else its window.
    static func groupIdentifier(of item: any UIFocusEnvironment) -> String? {
        for env in ancestors(of: item) {
            if let id = env.focusGroupIdentifier { return id }
        }
        var view = (item as? UIView)?.superview
        while let v = view {
            // By identity: two scroll views can share a type and frame, and a frame changes on rotation.
            if v is UIScrollView { return "scroll view \(UInt(bitPattern: ObjectIdentifier(v).hashValue))" }
            if v is UIWindow { return "window" }
            view = v.superview
        }
        return item is UIView ? "window" : nil
    }

    struct Group {
        var identifier: String
        var items: [any UIFocusItem]
    }

    /// The groups under an environment in reading order (of their first items), each with its items.
    static func groups(in environment: any UIFocusEnvironment) -> [Group] {
        let root: UIView? = switch environment {
        case let v as UIView: v
        case let c as UIViewController: c.viewIfLoaded
        default: searchRoot()
        }
        guard let root else { return [] }
        var groups: [Group] = []
        for case let item as any UIFocusItem in candidates(in: root) where isFocusable(item) {
            let id = groupIdentifier(of: item) ?? "window"
            if let i = groups.firstIndex(where: { $0.identifier == id }) { groups[i].items.append(item) } else { groups.append(Group(identifier: id, items: [item])) }
        }
        return groups
    }

    /// The item Tab focuses in a group: the one last focused there, else the one with the highest
    /// `focusGroupPriority`, else the first.
    static func entryItem(of group: Group) -> (any UIFocusItem)? {
        if let last = lastInGroup[group.identifier]?.value as? any UIFocusItem, group.items.contains(where: { $0 === last }), isFocusable(last) {
            return last
        }
        let prioritized = group.items.filter { $0.focusGroupPriorityValue > UIFocusGroupPriority.ignored.rawValue }
        if let best = prioritized.max(by: { $0.focusGroupPriorityValue < $1.focusGroupPriorityValue }) { return best }
        return group.items.first
    }

    // MARK: Keys

    static let tab: Int32 = 61
    static let arrows: [Int32: UIFocusHeading] = [19: .up, 20: .down, 21: .left, 22: .right]
    /// Return, the D-pad's center, Space and the keypad's Enter.
    static let selectKeys: Set<Int32> = [66, 23, 62, 160]

    /// A hardware key no responder took. Returns whether it moved or used focus.
    static func handleKey(code: Int32, shift: Bool) -> Bool {
        // The arrows belong to text being edited (they move its caret), as on an iPad.
        if arrows[code] != nil, UIResponder._firstResponder is UIKeyInput { return false }
        if code == tab || arrows[code] != nil {
            let heading: UIFocusHeading = code == tab ? (shift ? .previous : .next) : arrows[code]!
            guard let current = focusedItem else {
                // The first key engages focus on the frontmost screen's preferred item.
                guard let root = searchRoot() else { return false }
                let start: any UIFocusEnvironment
                if let window = root as? UIWindow { start = window } else if let vc = root.next as? UIViewController { start = vc } else { start = root }
                guard let item = preferredItem(from: start) ?? (candidates(in: root).first as? any UIFocusItem) else { return false }
                isEngaged = true
                return update(to: item, heading: heading)
            }
            isEngaged = true
            if code == tab { return moveGroup(from: current, forward: !shift) }
            return move(from: current, heading: heading)
        }
        if selectKeys.contains(code), isEngaged, let item = focusedItem as? UIResponder {
            // Text inputs type the key themselves once they're editing.
            if item.isFirstResponder, item is UIKeyInput { return false }
            _AccessibilityActions.activate(item)
            return true
        }
        return false
    }

    /// Tab in a text field that has no next field in its group: the next group, or the next of its own group's
    /// other items. Returns whether there was anywhere to go.
    static func leave(_ field: UITextField, forward: Bool) -> Bool {
        guard isFocusable(field), let root = searchRoot() else { return false }
        let all = groups(in: root)
        guard let own = all.first(where: { $0.items.contains { $0 === field } }) else { return false }
        var target: (any UIFocusItem)?
        if all.count > 1 {
            let i = all.firstIndex { $0.identifier == own.identifier } ?? 0
            target = entryItem(of: all[(i + (forward ? 1 : all.count - 1)) % all.count])
        } else if own.items.contains(where: { !($0 is UITextField) }), let i = own.items.firstIndex(where: { $0 === field }) {
            target = own.items[(i + (forward ? 1 : own.items.count - 1)) % own.items.count]
        }
        guard let target, target !== field else { return false }
        isEngaged = true
        focused = field
        return update(to: target, heading: forward ? .next : .previous)
    }

    /// A text input became first responder by touch or in code: keyboard focus, once in use, is on it too.
    static func firstResponderDidChange(to responder: UIResponder?) {
        guard isEngaged, let item = responder as? any UIFocusItem, responder is any UIKeyInput, focused !== item, isFocusable(item) else { return }
        _ = update(to: item, heading: [])
    }

    /// Moves to the next or previous group, wrapping around.
    static func moveGroup(from current: any UIFocusItem, forward: Bool) -> Bool {
        let all = groups(in: searchRoot().map { $0 as any UIFocusEnvironment } ?? current)
        guard !all.isEmpty else { return false }
        let currentGroup = groupIdentifier(of: current)
        let index = all.firstIndex { $0.identifier == currentGroup }
        guard all.count > 1 || index == nil else {
            postMovementDidFail(from: current, heading: forward ? .next : .previous)
            return true
        }
        let next = index.map { (forward ? $0 + 1 : $0 - 1 + all.count) % all.count } ?? 0
        guard let item = entryItem(of: all[next]) else { return false }
        return update(to: item, heading: forward ? .next : .previous)
    }

    /// Moves to the nearest item in the direction within the focused group (focus guides anywhere count).
    /// Items whose span across the direction overlaps the focused item's come first.
    static func move(from current: any UIFocusItem, heading: UIFocusHeading) -> Bool {
        guard let root = searchRoot() else { return false }
        let group = groupIdentifier(of: current)
        let from = frame(of: current)
        var best: (object: AnyObject, inBeam: Bool, score: CGFloat)?
        for candidate in candidates(in: root, guides: true) where candidate !== current {
            if let item = candidate as? any UIFocusItem, !(candidate is UIFocusGuide) {
                guard isFocusable(item), groupIdentifier(of: item) == group else { continue }
            } else if let guide = candidate as? UIFocusGuide {
                // A guide that leads back to the focused item goes nowhere.
                if guide.preferredFocusEnvironments.contains(where: { $0 === current }) { continue }
            }
            let to = frame(of: candidate)
            guard !to.isNull, let (inBeam, score) = score(from: from, to: to, heading: heading) else { continue }
            if let b = best, (b.inBeam && !inBeam) || (b.inBeam == inBeam && b.score <= score) { continue }
            best = (candidate, inBeam, score)
        }
        var target: (any UIFocusItem)?
        if let guide = best?.object as? UIFocusGuide {
            for p in guide.preferredFocusEnvironments {
                if let item = preferredItem(from: p) { target = item; break }
            }
        } else {
            target = best?.object as? any UIFocusItem
        }
        // Entering a list that remembers its last focused row returns there.
        if let cell = target as? UIView, let remembered = rememberedCell(entering: cell, from: current) { target = remembered }
        guard let target, target !== current else {
            postMovementDidFail(from: current, heading: heading)
            return true
        }
        return update(to: target, heading: heading)
    }

    /// How far `to` is from `from` in the direction; nil when it isn't that way.
    static func score(from: CGRect, to: CGRect, heading: UIFocusHeading) -> (inBeam: Bool, score: CGFloat)? {
        let primary: CGFloat, overlapLow: CGFloat, overlapHigh: CGFloat, centerOffset: CGFloat
        switch heading {
        case .right:
            guard to.minX >= from.maxX - 1 || (to.midX > from.midX && to.minX > from.minX) else { return nil }
            primary = max(0, to.minX - from.maxX)
            (overlapLow, overlapHigh, centerOffset) = (max(from.minY, to.minY), min(from.maxY, to.maxY), abs(to.midY - from.midY))
        case .left:
            guard to.maxX <= from.minX + 1 || (to.midX < from.midX && to.maxX < from.maxX) else { return nil }
            primary = max(0, from.minX - to.maxX)
            (overlapLow, overlapHigh, centerOffset) = (max(from.minY, to.minY), min(from.maxY, to.maxY), abs(to.midY - from.midY))
        case .down:
            guard to.minY >= from.maxY - 1 || (to.midY > from.midY && to.minY > from.minY) else { return nil }
            primary = max(0, to.minY - from.maxY)
            (overlapLow, overlapHigh, centerOffset) = (max(from.minX, to.minX), min(from.maxX, to.maxX), abs(to.midX - from.midX))
        case .up:
            guard to.maxY <= from.minY + 1 || (to.midY < from.midY && to.maxY < from.maxY) else { return nil }
            primary = max(0, from.minY - to.maxY)
            (overlapLow, overlapHigh, centerOffset) = (max(from.minX, to.minX), min(from.maxX, to.maxX), abs(to.midX - from.midX))
        default:
            return nil
        }
        let inBeam = overlapHigh > overlapLow
        let gap = inBeam ? 0 : overlapLow - overlapHigh
        return (inBeam, inBeam ? primary * 4 + centerOffset : primary + gap * 2 + centerOffset * 0.5)
    }

    private static func rememberedCell(entering view: UIView, from current: any UIFocusItem) -> (any UIFocusItem)? {
        let list = view._focusList
        guard let list, !((current as? UIView)?.isDescendant(of: list) ?? false) else { return nil }
        return listPreferredItem(list)
    }

    // MARK: Updates

    /// Asks for an update from the environment at the next main-queue turn, when focus is inside it (or
    /// nothing has focus yet).
    static func setNeedsFocusUpdate(_ environment: any UIFocusEnvironment) {
        guard isEngaged else { return }
        if let current = focusedItem, !_FocusEngine.environment(environment, contains: current) { return }
        schedule(environment)
    }

    static func requestFocusUpdate(to environment: any UIFocusEnvironment) {
        guard isEngaged else { return }
        schedule(environment)
    }

    static func updateFocusIfNeeded(_ environment: any UIFocusEnvironment) {
        guard pendingRequest != nil else { return }
        performPendingUpdate()
    }

    private static func schedule(_ environment: any UIFocusEnvironment) {
        pendingRequest = environment
        guard !updateScheduled else { return }
        updateScheduled = true
        DispatchQueue.main.async {
            MainActor.assumeIsolated {
                updateScheduled = false
                performPendingUpdate()
            }
        }
    }

    static func performPendingUpdate() {
        guard let environment = pendingRequest as? any UIFocusEnvironment else { return }
        pendingRequest = nil
        guard let item = preferredItem(from: environment) else { return }
        _ = update(to: item, heading: [])
    }

    /// After a push, pop, presentation or dismissal: focus moves into the new screen, back to the item it
    /// had there (`restoresFocusAfterTransition`), or to its preferred item.
    static func screenDidChange() {
        guard isEngaged else { return }
        DispatchQueue.main.async {
            MainActor.assumeIsolated {
                guard let root = searchRoot(), let window = root.window, let rootVC = window.rootViewController else { return }
                var top = topController(from: rootVC)
                while let child = visibleChild(of: top) { top = child }
                if let current = focusedItem as? UIView, let view = top.viewIfLoaded, current.isDescendant(of: view) { return }
                if top.restoresFocusAfterTransition, let saved = lastInViewController[ObjectIdentifier(top)],
                   saved.controller.value === top, let item = saved.item.value as? any UIFocusItem, isFocusable(item) {
                    _ = update(to: item, heading: [])
                    return
                }
                if let item = preferredItem(from: top) { _ = update(to: item, heading: []) }
            }
        }
    }

    private static func visibleChild(of controller: UIViewController) -> UIViewController? {
        if let nav = controller as? UINavigationController { return nav.topViewController }
        if let tabs = controller as? UITabBarController { return tabs.selectedViewController }
        return nil
    }

    /// Moves focus to `next`, if every environment around the two items agrees. Returns whether it moved.
    @discardableResult
    static func update(to next: (any UIFocusItem)?, heading: UIFocusHeading) -> Bool {
        let previous = focusedItem
        if let next, next === previous { return true }
        let context = UIFocusUpdateContext()
        context._configure(previous: previous, next: next, heading: heading)
        var environments: [any UIFocusEnvironment] = []
        for env in (previous.map(ancestors(of:)) ?? []) + (next.map(ancestors(of:)) ?? []) where !environments.contains(where: { $0 === env }) {
            environments.append(env)
        }
        guard environments.allSatisfy({ $0.shouldUpdateFocus(in: context) }) else {
            if let previous { postMovementDidFail(from: previous, heading: heading, context: context) }
            return false
        }
        // Lists' delegates have a say about their rows.
        let lists = listContexts(previous: previous, next: next, heading: heading, environments: environments)
        for list in lists where !list.shouldUpdate() {
            if let previous { postMovementDidFail(from: previous, heading: heading, context: context) }
            return false
        }
        focused = next
        // Cells' and headers' configurations follow focus like selection.
        for case let item? in [previous, next] {
            (item as? UITableViewCell)?.setNeedsUpdateConfiguration()
            (item as? UICollectionViewCell)?.setNeedsUpdateConfiguration()
            (item as? UITableViewHeaderFooterView)?.setNeedsUpdateConfiguration()
            (item as? UIControl)?._pointerOrFocusDidChange()
        }
        if let next { remember(next) }
        let coordinator = UIFocusAnimationCoordinator()
        for env in environments { env.didUpdateFocus(in: context, with: coordinator) }
        for list in lists { list.didUpdate(coordinator) }
        coordinator._run()
        NotificationCenter.default.post(name: UIFocusSystem.didUpdateNotification, object: system, userInfo: [
            UIFocusSystem.focusUpdateContextUserInfoKey: context, UIFocusSystem.animationCoordinatorUserInfoKey: coordinator,
        ])
        afterUpdate(previous: previous, next: next, keyboard: !heading.isEmpty)
        Platforms.current?.requestFrame()
        return true
    }

    private static func remember(_ item: any UIFocusItem) {
        if let group = groupIdentifier(of: item) { lastInGroup[group] = _WeakItem(item) }
        for env in ancestors(of: item) {
            if let controller = env as? UIViewController {
                lastInViewController[ObjectIdentifier(controller)] = (_WeakItem(controller), _WeakItem(item))
            }
        }
        if let cell = item as? UIView, let list = cell._focusList {
            if let table = list as? UITableView, table.remembersLastFocusedIndexPath, let c = cell as? UITableViewCell, let ip = table.indexPath(for: c) {
                lastIndexPath[ObjectIdentifier(table)] = ip
            }
            if let grid = list as? UICollectionView, grid.remembersLastFocusedIndexPath, let c = cell as? UICollectionViewCell, let ip = grid.indexPath(for: c) {
                lastIndexPath[ObjectIdentifier(grid)] = ip
            }
        }
    }

    /// What follows focus: text inputs edit while focused, lists select the focused row when selection follows
    /// focus, and scroll views scroll the item into view.
    private static func afterUpdate(previous: (any UIFocusItem)?, next: (any UIFocusItem)?, keyboard: Bool) {
        if let old = previous as? UIResponder, old.isFirstResponder, old is UIKeyInput, next !== old { old.resignFirstResponder() }
        if keyboard, let input = next as? UIResponder, input is UIKeyInput, input.canBecomeFirstResponder { input.becomeFirstResponder() }
        if let cell = next as? UITableViewCell, let table = cell._focusList as? UITableView, let ip = table.indexPath(for: cell), !cell.isSelected,
           table.selectionFollowsFocus, table._delegate.flatMap({ d in _OptionalRequirement.probe { d.tableView(table, selectionFollowsFocusForRowAt: ip) } }) ?? true {
            _ = table._accessibilitySelect(cell)
        }
        if let cell = next as? UICollectionViewCell, let grid = cell._focusList as? UICollectionView, let ip = grid.indexPath(for: cell), !cell.isSelected,
           grid.selectionFollowsFocus, grid._delegate.flatMap({ d in _OptionalRequirement.probe { d.collectionView(grid, selectionFollowsFocusForItemAt: ip) } }) ?? true {
            _ = grid._accessibilitySelect(cell)
        }
        if let view = next as? UIView {
            var ancestor = view.superview
            while let a = ancestor {
                if let scroll = a as? UIScrollView, scroll.isScrollEnabled {
                    scroll.scrollRectToVisible(view.convert(view.bounds, to: scroll).insetBy(dx: -8, dy: -8), animated: true)
                    break
                }
                ancestor = a.superview
            }
        }
    }

    /// A list among the environments, with the contexts its delegate gets.
    struct ListUpdate {
        var shouldUpdate: () -> Bool
        var didUpdate: (UIFocusAnimationCoordinator) -> Void
    }

    private static func listContexts(previous: (any UIFocusItem)?, next: (any UIFocusItem)?, heading: UIFocusHeading,
                                     environments: [any UIFocusEnvironment]) -> [ListUpdate] {
        var result: [ListUpdate] = []
        for env in environments {
            if let table = env as? UITableView, let delegate = table._delegate {
                let context = UITableViewFocusUpdateContext()
                context._configure(previous: previous, next: next, heading: heading)
                context._previousIndexPath = (previous as? UITableViewCell).flatMap { table.indexPath(for: $0) }
                context._nextIndexPath = (next as? UITableViewCell).flatMap { table.indexPath(for: $0) }
                result.append(ListUpdate(
                    shouldUpdate: { _OptionalRequirement.probe { delegate.tableView(table, shouldUpdateFocusIn: context) } ?? true },
                    didUpdate: { delegate.tableView(table, didUpdateFocusIn: context, with: $0) }))
            }
            if let grid = env as? UICollectionView, let delegate = grid._delegate {
                let context = UICollectionViewFocusUpdateContext()
                context._configure(previous: previous, next: next, heading: heading)
                context._previousIndexPath = (previous as? UICollectionViewCell).flatMap { grid.indexPath(for: $0) }
                context._nextIndexPath = (next as? UICollectionViewCell).flatMap { grid.indexPath(for: $0) }
                result.append(ListUpdate(
                    shouldUpdate: { _OptionalRequirement.probe { delegate.collectionView(grid, shouldUpdateFocusIn: context) } ?? true },
                    didUpdate: { delegate.collectionView(grid, didUpdateFocusIn: context, with: $0) }))
            }
        }
        return result
    }

    private static func postMovementDidFail(from current: any UIFocusItem, heading: UIFocusHeading, context: UIFocusUpdateContext? = nil) {
        let context = context ?? {
            let c = UIFocusUpdateContext()
            c._configure(previous: current, next: nil, heading: heading)
            return c
        }()
        NotificationCenter.default.post(name: UIFocusSystem.movementDidFailNotification, object: system,
                                        userInfo: [UIFocusSystem.focusUpdateContextUserInfoKey: context])
    }

    // MARK: Halo

    /// The halo's width and its gap from an item it surrounds, in points.
    static let haloWidth: CGFloat = 3

    /// The focused item's halo in screen points: the ring's frame, corner radius, color and clip.
    struct Halo: Equatable {
        var frame: CGRect
        var cornerRadius: CGFloat
        var color: UIColor
        var clip: CGRect?
    }

    static func halo() -> Halo? {
        guard isEngaged, let view = focusedItem as? UIView, let window = view.window, !window.isHidden else { return nil }
        // nil: no effect. The default effect is a halo around the bounds with the layer's corner radius.
        guard let effect = view.focusEffect else { return nil }
        let halo = effect as? UIFocusHaloEffect
        let reference = halo?.referenceView ?? view
        var shape = reference.bounds
        var radius = reference.layer.cornerRadius
        switch halo?._shape {
        case .rect(let r)?: shape = r; radius = 0
        case .roundedRect(let r, let corner, _)?: shape = r; radius = corner
        case .path(let path)?: shape = path.bounds
        case nil: break
        }
        let inside = halo?.position == .inside
        let inset = inside ? haloWidth / 2 : -haloWidth * 1.5
        let ring = reference.convert(shape, to: nil).insetBy(dx: inset, dy: inset).offsetBy(dx: window.frame.minX, dy: window.frame.minY)
        var clipView = halo?.containerView
        if clipView == nil {
            var a = view.superview
            while let s = a, !(s is UIScrollView) { a = s.superview }
            clipView = a
        }
        let clip = clipView.map { $0.convert($0.bounds, to: nil).offsetBy(dx: window.frame.minX, dy: window.frame.minY) }
        return Halo(frame: ring, cornerRadius: max(0, radius - inset), color: view.tintColor.resolvedColor(with: view.traitCollection), clip: clip)
    }

    /// The halo as a render node drawn over the windows (UIApplication's frame adds it).
    static func haloNode() -> RenderNode? {
        guard let halo = halo(), halo.frame.width > 0, halo.frame.height > 0 else { return nil }
        var ring = RenderNode()
        let origin = halo.clip?.origin ?? .zero
        ring.transform = .translation(Float(halo.frame.minX - origin.x), Float(halo.frame.minY - origin.y))
        ring.bounds = SIMD4(0, 0, Float(halo.frame.width), Float(halo.frame.height))
        ring.borderWidth = Float(haloWidth)
        ring.borderColor = renderColor(halo.color)
        ring.cornerRadius = Float(halo.cornerRadius)
        guard let clip = halo.clip else { return ring }
        var container = RenderNode()
        container.transform = .translation(Float(clip.minX), Float(clip.minY))
        container.bounds = SIMD4(0, 0, Float(clip.width), Float(clip.height))
        container.masksToBounds = true
        container.children = [ring]
        return container
    }

    static func renderColor(_ color: UIColor) -> Color {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        _ = color.getRed(&r, green: &g, blue: &b, alpha: &a)
        return Color(straightR: Float(r), g: Float(g), b: Float(b), a: Float(a))
    }

    // MARK: Descriptions

    static func describe(_ object: AnyObject) -> String {
        let type = String(describing: Swift.type(of: object))
        if let view = object as? UIView {
            let label = view.accessibilityLabel.map { " \"\($0)\"" } ?? ""
            let f = view.frame
            return "<\(type)\(label) frame=(\(Int(f.minX)) \(Int(f.minY)); \(Int(f.width)) \(Int(f.height)))>"
        }
        if let controller = object as? UIViewController, let title = controller.title { return "<\(type) \"\(title)\">" }
        return "<\(type)>"
    }
}

extension UIFocusItem {
    /// The priority as a number; items that don't say are ignored.
    @MainActor var focusGroupPriorityValue: Int {
        if let view = self as? UIView { return view.focusGroupPriority.rawValue }
        return _OptionalRequirement.probe { self.focusGroupPriority }?.rawValue ?? UIFocusGroupPriority.ignored.rawValue
    }
}
