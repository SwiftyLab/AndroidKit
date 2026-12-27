import Foundation
import CoreGraphics
import UIKitFoundationShims

// `UIView.appearance()` and its variants.
//
// iOS's proxy intercepts any setter through the Objective-C runtime. Here a proxy is a real instance of the
// class that never enters a window, flagged so that the setters of the properties UIKit marks
// `UI_APPEARANCE_SELECTOR` (and a few that work on iOS without the mark, such as `tintColor`) record what they
// were given. Each of those setters calls `_appearanceDidSet`, which also notes on ordinary views that the
// property was set, so that a view's own value wins over its class's proxies.
//
// A view gets its proxies' values when it enters a window, before `didMoveToWindow()`, and when its traits
// change so that other proxies apply. `UIBarItem`s use the same registry, but a bar reads their proxies when it
// shows them (see Bars/BarItemExtras.swift).

/// A property or setter method that can be set through an appearance proxy.
enum _AppearanceSlot: UInt8 {
    case backgroundColor, tintColor
    case activityIndicatorColor
    case buttonContentEdgeInsets, buttonTitleColor, buttonTitleShadowColor, buttonBackgroundImage, buttonSymbolConfiguration
    case labelFont, labelTextColor, labelVibrancy, labelShadowColor, labelShadowOffset, labelHighlightedTextColor
    case navigationBarStyle, navigationBarTranslucent, navigationBarTint, navigationBarTitleAttributes,
         navigationBarLargeTitleAttributes, navigationBarShadowImage, navigationBarBackIndicatorImage,
         navigationBarBackIndicatorMask, navigationBarBackgroundImage
    case navigationBarLargeTitles, navigationBarTitleAdjustment
    case navigationBarStandard, navigationBarCompact, navigationBarScrollEdge, navigationBarCompactScrollEdge
    case pageIndicatorTint, currentPageIndicatorTint
    case progressTint, progressTrackTint, progressImage, progressTrackImage
    case refreshControlTitle
    case searchBarTint, searchBarBackgroundImage, searchBarScopeBackgroundImage, searchBarFieldBackgroundImage,
         searchBarIcon, searchBarScopeButtonBackgroundImage, searchBarScopeButtonDividerImage,
         searchBarScopeButtonTitleAttributes, searchBarFieldBackgroundAdjustment, searchBarTextAdjustment,
         searchBarIconAdjustment
    case segmentBackgroundImage, segmentDividerImage, segmentTitleAttributes, segmentContentAdjustment, segmentSelectedTint
    case sliderMinimumTint, sliderMaximumTint, sliderThumbTint
    case stepperBackgroundImage, stepperDividerImage, stepperIncrementImage, stepperDecrementImage
    case switchOnTint, switchThumbTint, switchOnImage, switchOffImage
    case tabBarStyle, tabBarTint, tabBarBackgroundImage, tabBarSelectionIndicatorImage, tabBarShadowImage
    case tabBarUnselectedTint, tabBarSelectedImageTint, tabBarItemPositioning, tabBarItemWidth, tabBarItemSpacing
    case tabBarStandard, tabBarScrollEdge
    case tableSeparatorInset, tableSeparatorColor, tableSeparatorEffect, tableIndexColor, tableIndexBackground,
         tableIndexTrackingBackground, tableHeaderTopPadding
    case cellSeparatorInset, cellFocusStyle
    case toolbarStyle, toolbarTranslucent, toolbarTint, toolbarBackgroundImage, toolbarShadowImage
    case toolbarStandard, toolbarCompact, toolbarScrollEdge, toolbarCompactScrollEdge
    case textFont, textColor, textKeyboardAppearance
    /// A method of the app's that its proxy replays on each view (`replaysAppearanceMethod`); `a` tells them apart.
    case appMethod

    /// The bar appearance that replaces a bar's older properties: once it's set, they're ignored, as on iOS.
    var replacement: _AppearanceSlot? {
        switch self {
        case .navigationBarStyle, .navigationBarTranslucent, .navigationBarTint, .navigationBarTitleAttributes,
             .navigationBarLargeTitleAttributes, .navigationBarShadowImage, .navigationBarBackIndicatorImage,
             .navigationBarBackIndicatorMask, .navigationBarBackgroundImage: .navigationBarStandard
        case .toolbarStyle, .toolbarTranslucent, .toolbarTint, .toolbarBackgroundImage, .toolbarShadowImage: .toolbarStandard
        case .tabBarStyle, .tabBarTint, .tabBarBackgroundImage, .tabBarSelectionIndicatorImage, .tabBarShadowImage: .tabBarStandard
        default: nil
        }
    }
}

/// A slot with the values of its setter's other parameters (a control state, bar metrics): each combination is
/// set, and overridden, on its own.
struct _AppearanceKey: Hashable {
    var slot: _AppearanceSlot
    var a = 0, b = 0, c = 0
}

/// Which properties of a view were set: 127 slots, and whether the view is a proxy.
struct _AppearanceFlags: Equatable {
    private var low: UInt64 = 0, high: UInt64 = 0
    private static var proxyBit: UInt64 { 1 << 63 }

    var isProxy: Bool {
        get { high & Self.proxyBit != 0 }
        set { if newValue { high |= Self.proxyBit } else { high &= ~Self.proxyBit } }
    }
    var isEmpty: Bool { low == 0 && high == 0 }
    func contains(_ slot: _AppearanceSlot) -> Bool {
        let i = slot.rawValue
        return i < 64 ? low & (1 << UInt64(i)) != 0 : high & (1 << UInt64(i - 64)) != 0
    }
    mutating func insert(_ slot: _AppearanceSlot) {
        let i = slot.rawValue
        if i < 64 { low |= 1 << UInt64(i) } else { high |= 1 << UInt64(i - 64) }
    }
}

// MARK: - Registry

@MainActor enum _Appearance {
    /// A proxy and what was set through it.
    final class Entry {
        let cls: AnyClass
        let trait: UITraitCollection?
        /// The container classes, innermost first, as they're given; nil for none.
        let containers: [AnyClass]?
        let proxy: NSObject
        /// How far the class is from the root: a subclass's proxy is more specific than its superclass's.
        let depth: Int
        /// The containers' depths, outermost first.
        let containerDepths: [Int]
        let order: Int
        var records: [_AppearanceKey: Record] = [:]

        init(cls: AnyClass, trait: UITraitCollection?, containers: [AnyClass]?, proxy: NSObject, order: Int) {
            self.cls = cls
            self.trait = trait
            self.containers = containers
            self.proxy = proxy
            self.order = order
            depth = Self.depth(of: cls)
            containerDepths = containers?.reversed().map(Self.depth) ?? []
        }

        private static func depth(of cls: AnyClass) -> Int {
            var depth = 0
            var c: AnyClass? = cls
            while let current = c { depth += 1; c = _getSuperclass(current) }
            return depth
        }
    }

    struct Record {
        let order: Int
        let apply: (UIView) -> Void
    }

    private(set) static var entries: [Entry] = []
    private static var lastOrder = 0
    /// Whether anything was set through a view's proxy: until then views only pay for this check.
    private static var hasRecords = false
    /// The entries for each class seen, its superclasses' included.
    private static var entriesByClass: [ObjectIdentifier: [Entry]] = [:]
    /// The view whose properties are being set by UIKit (a proxy's value, a default) rather than by the app.
    fileprivate(set) static var target: UIView?
    /// While a proxy's value is applied to `target`, the property it's for: the app may set others of the view's
    /// from there (a subclass's `tintColorDidChange()`), and those count as the view's own.
    fileprivate(set) static var targetKey: _AppearanceKey?
    /// True while a proxy is initialized: a view that would observe notifications from its initializer doesn't.
    private(set) static var isMakingProxy = false
    /// The proxies being initialized, innermost last, with the object each `init` made once it has got that far.
    private static var making: [(cls: AnyClass, object: NSObject?)] = []

    /// Called by the root initializers of the classes that have proxies, while one is being made.
    static func madeWhileMakingProxy(_ object: NSObject) {
        guard let last = making.indices.last, making[last].object == nil, type(of: object) == making[last].cls else { return }
        making[last].object = object
    }

    /// The proxy for a class and its conditions: always the same one for the same conditions, as on iOS.
    static func proxy<T: NSObject>(for cls: T.Type, trait: UITraitCollection?, containers: [any UIAppearanceContainer.Type]?, make: () -> T) -> T {
        var classes: [AnyClass]? = containers?.compactMap { $0 as? AnyClass }
        if classes?.isEmpty == true { classes = nil }
        let ids = classes?.map { ObjectIdentifier($0) }
        func existing() -> T? {
            entries.first { entry in
                entry.cls == cls && entry.containers?.map({ ObjectIdentifier($0) }) == ids
                    && (entry.trait === trait || (entry.trait != nil && trait != nil && entry.trait!.isEqual(trait)))
            }?.proxy as? T
        }
        if let found = existing() { return found }
        // Making a proxy runs the class's initializer, which may itself style the class through its proxy. The
        // one that asks for becomes the proxy; the one its own initializer asks for in turn is that object, so
        // that it ends there. Nothing is lost: the same lines run again on the real proxy.
        if making.lazy.filter({ $0.cls == cls }).count > 1 {
            guard let object = making.last(where: { $0.cls == cls })?.object as? T else {
                fatalError("UIKit: \(cls)'s initializer uses the class's appearance proxy before it calls super.init, "
                    + "but on Android making the proxy runs that initializer. Move it after super.init.")
            }
            return object
        }
        making.append((cls, nil))
        isMakingProxy = true
        let made = make()
        making.removeLast()
        isMakingProxy = !making.isEmpty
        if let found = existing() { return found }
        lastOrder += 1
        entries.append(Entry(cls: cls, trait: trait, containers: classes, proxy: made, order: lastOrder))
        entriesByClass = [:]
        return made
    }

    fileprivate static func record(_ key: _AppearanceKey, on proxy: UIView, _ apply: @escaping (UIView) -> Void) {
        guard let entry = entries.first(where: { $0.proxy === proxy }) else { return }
        lastOrder += 1
        entry.records[key] = Record(order: lastOrder, apply: apply)
        hasRecords = true
    }

    private static func entries(for object: NSObject) -> [Entry] {
        let id = ObjectIdentifier(type(of: object))
        if let known = entriesByClass[id] { return known }
        let found = entries.filter { object.isKind(of: $0.cls) }
        entriesByClass[id] = found
        return found
    }

    // MARK: Matching

    /// The entries that apply to `object`, the winning one last. `containers` are the objects it's in, the
    /// window first.
    ///
    /// As on iOS: an entry with containers beats one without, and between two, the one whose containers are
    /// found first reading the hierarchy from the window down, then the one with more of them. After that a
    /// subclass's beats its superclass's, then a container's subclass its superclass, more traits beat fewer, and
    /// the proxy made last wins. (With as many traits, iOS also puts some before others, e.g. a vertical size
    /// class before a style.)
    static func matches(for object: NSObject, traits: UITraitCollection?, containers: () -> [NSObject]) -> [Entry] {
        guard !entries.isEmpty else { return [] }
        let candidates = entries(for: object)
        guard !candidates.isEmpty else { return [] }
        var chain: [NSObject]?
        var matched: [(entry: Entry, path: [Int])] = []
        for entry in candidates {
            if let trait = entry.trait {
                guard let traits, traits.containsTraits(in: trait) else { continue }
            }
            var path: [Int] = []
            if let classes = entry.containers {
                if chain == nil { chain = containers() }
                guard let found = Self.path(of: classes, in: chain!) else { continue }
                path = found
            }
            matched.append((entry, path))
        }
        guard matched.count > 1 else { return matched.map(\.entry) }
        return matched.sorted { loses($0, to: $1) }.map(\.entry)
    }

    /// Where the container classes (innermost first) are found in `chain` (outermost first), or nil.
    private static func path(of classes: [AnyClass], in chain: [NSObject]) -> [Int]? {
        var path: [Int] = []
        var i = 0
        for cls in classes.reversed() {
            while i < chain.count, !chain[i].isKind(of: cls) { i += 1 }
            guard i < chain.count else { return nil }
            path.append(i)
            i += 1
        }
        return path
    }

    private static func loses(_ x: (entry: Entry, path: [Int]), to y: (entry: Entry, path: [Int])) -> Bool {
        if x.path != y.path {
            if x.path.isEmpty || y.path.isEmpty { return x.path.isEmpty }
            for (p, q) in zip(x.path, y.path) where p != q { return p > q }
            return x.path.count < y.path.count
        }
        if x.entry.depth != y.entry.depth { return x.entry.depth < y.entry.depth }
        for (p, q) in zip(x.entry.containerDepths, y.entry.containerDepths) where p != q { return p < q }
        let a = x.entry.trait?._values.count ?? 0, b = y.entry.trait?._values.count ?? 0
        if a != b { return a < b }
        return x.entry.order < y.entry.order
    }

    /// The views and view controllers around `view`, the window first.
    static func containers(of view: UIView, includingSelf: Bool = false) -> [NSObject] {
        var chain: [NSObject] = includingSelf ? [view] : []
        var v: UIView? = view
        while let current = v {
            if let controller = current._viewController { chain.append(controller) }
            v = current.superview
            if let v { chain.append(v) }
        }
        return chain.reversed()
    }

    // MARK: Applying

    /// Gives a view that entered a window its proxies' values.
    static func apply(to view: UIView) {
        guard hasRecords, !view._ignoresAppearanceProxies else { return }
        let candidates = entries(for: view)
        guard candidates.contains(where: { !$0.records.isEmpty }), !view._isAppearanceProxy else { return }
        let traits = candidates.contains { $0.trait != nil } ? view.traitCollection : nil
        apply(matches(for: view, traits: traits) { containers(of: view) }, to: view)
    }

    /// A view in a window got other traits: applies its proxies again if others match now.
    static func traitsChanged(_ view: UIView, from previous: UITraitCollection, to current: UITraitCollection) {
        guard hasRecords, view.window != nil, !view._ignoresAppearanceProxies else { return }
        let candidates = entries(for: view)
        guard candidates.contains(where: { entry in
            guard let trait = entry.trait, !entry.records.isEmpty else { return false }
            return previous.containsTraits(in: trait) != current.containsTraits(in: trait)
        }) else { return }
        apply(matches(for: view, traits: current) { containers(of: view) }, to: view)
    }

    private static func apply(_ matched: [Entry], to view: UIView) {
        var winners: [_AppearanceKey: Record] = [:]
        for entry in matched {
            for (key, record) in entry.records where !view._hasSetAppearance(key) { winners[key] = record }
        }
        guard !winners.isEmpty else { return }
        winners = winners.filter { key, _ in
            guard let replacement = key.slot.replacement.map({ _AppearanceKey(slot: $0) }) else { return true }
            return winners[replacement] == nil && !view._hasSetAppearance(replacement)
        }
        view._withoutAppearanceTracking {
            // In the order the app set them: some setters build on others (a bar's style and tint).
            for (key, record) in winners.sorted(by: { $0.value.order < $1.value.order }) {
                _Appearance.targetKey = key
                record.apply(view)
            }
        }
    }

    /// Forgets every proxy (for tests).
    static func _reset() {
        entries = []
        entriesByClass = [:]
        hasRecords = false
    }
}

// MARK: - Views

extension UIView {
    /// Whether the view is an appearance proxy, which never shows.
    var _isAppearanceProxy: Bool { _appearanceFlags.isProxy }

    func _hasSetAppearance(_ key: _AppearanceKey) -> Bool {
        _appearanceFlags.contains(key.slot) || _appearanceKeys.contains(key)
    }

    /// Runs `body`, in which UIKit sets the view's own properties (defaults, colors resolved again): they don't
    /// count as set by the app, so proxies still apply to them.
    func _withoutAppearanceTracking<T>(_ body: () -> T) -> T {
        let outer = (_Appearance.target, _Appearance.targetKey)
        _Appearance.target = self
        _Appearance.targetKey = nil
        defer { (_Appearance.target, _Appearance.targetKey) = outer }
        return body()
    }

    /// Whether the property is being set by UIKit, or given its proxy's value, rather than set by the app.
    @inline(__always)
    private func _isSetByUIKit(_ key: _AppearanceKey) -> Bool {
        _Appearance.target === self && (_Appearance.targetKey == nil || _Appearance.targetKey == key)
    }

    /// Called by the setter of a property that can be set through a proxy. `apply` sets the value on another view,
    /// and captures nothing, so that ordinary views don't allocate a closure for it.
    @inline(__always)
    func _appearanceDidSet<Value>(_ slot: _AppearanceSlot, _ value: Value, _ apply: @escaping (UIView, Value) -> Void) {
        if _isSetByUIKit(_AppearanceKey(slot: slot)) { return }
        _appearanceFlags.insert(slot)
        if _appearanceFlags.isProxy { _Appearance.record(_AppearanceKey(slot: slot), on: self) { apply($0, value) } }
    }

    /// The same for a property: the value is read back through its key path.
    @inline(__always)
    func _appearanceDidSet<Root: UIView, Value>(_ slot: _AppearanceSlot, _ path: @autoclosure () -> ReferenceWritableKeyPath<Root, Value>) {
        if _isSetByUIKit(_AppearanceKey(slot: slot)) { return }
        _appearanceFlags.insert(slot)
        if _appearanceFlags.isProxy, let root = self as? Root {
            let path = path(), value = root[keyPath: path]
            _Appearance.record(_AppearanceKey(slot: slot), on: self) { ($0 as? Root)?[keyPath: path] = value }
        }
    }

    /// The same for a setter method with more parameters (a state, bar metrics), which `key` holds.
    func _appearanceDidSet(_ key: _AppearanceKey, _ apply: @escaping (UIView) -> Void) {
        if _isSetByUIKit(key) { return }
        if !_appearanceKeys.contains(key) { _appearanceKeys.append(key) }
        if _appearanceFlags.isProxy { _Appearance.record(key, on: self, apply) }
    }

    // MARK: The app's appearance methods

    /// Lets an app's own appearance method, one iOS's proxy replays on each view it styles, work the same way on
    /// Android, where a proxy can't intercept a method it doesn't know. Call it first in the method, with the
    /// method's work for one view: on a proxy it records `body` (by the calling method's name, so calling it again
    /// replaces it) and returns true, and the method should return; on any other view it returns false.
    ///
    /// ```swift
    /// func useBrandFont(_ ignored: String?) {
    ///     #if os(Android)
    ///     if replaysAppearanceMethod({ $0.useBrandFont(ignored) }) { return }
    ///     #endif
    ///     font = ...
    /// }
    /// ```
    @discardableResult
    public func replaysAppearanceMethod(_ body: @escaping @MainActor (Self) -> Void, method: String = #function) -> Bool {
        guard _appearanceFlags.isProxy else { return false }
        let key = _AppearanceKey(slot: .appMethod, a: method.hashValue)
        _Appearance.record(key, on: self) { view in
            if let view = view as? Self { body(view) }
        }
        return true
    }

    // MARK: Making a proxy

    /// Calls `UIView.init()` for the class it's called on, whatever subclass that is. Swift only lets a `required`
    /// initializer be called on a class value, and the one UIKit has, `init(coder:)`, traps in most apps'
    /// subclasses. A convenience initializer takes the class to make and calls that class's `init(frame:)`, so
    /// calling it by its symbol does what `MyView()` does: every stored property is initialized. A class without
    /// `init(frame:)` stops with Swift's message, "Use of unimplemented initializer 'init(frame:)' for class ...".
    @_silgen_name("$s5UIKit6UIViewCACycfC") private static func _makeFromFrame() -> UIView

    static func _appearanceProxy(trait: UITraitCollection? = nil, containers: [any UIAppearanceContainer.Type]? = nil) -> Self {
        func make<T: UIView>(_ cls: T.Type) -> T {
            _Appearance.proxy(for: cls, trait: trait, containers: containers) {
                let made = cls._makeFromFrame() as! T
                made._appearanceFlags.isProxy = true
                return made
            }
        }
        return make(self)
    }
}
