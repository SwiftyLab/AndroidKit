// More forms of existing view modifiers (isEnabled, names, newer task and preference spellings), transactions,
// and modifiers whose effect has no Android counterpart, kept as values or no-ops.
import UIKit

// MARK: - Transactions

/// A key for a value carried by a `Transaction`.
public protocol TransactionKey {
    associatedtype Value
    static var defaultValue: Value { get }
}

/// How a presentation dismisses when a transaction removes it.
public struct DismissBehavior: Sendable {
    let raw: Int
    public static let interactive = DismissBehavior(raw: 0)
    public static let destructive = DismissBehavior(raw: 1)
}

private enum _DismissBehaviorKey: TransactionKey { static var defaultValue: DismissBehavior { .interactive } }
private enum _TracksVelocityKey: TransactionKey { static var defaultValue: Bool { false } }
private enum _ScrollTargetAnchorKey: TransactionKey { static var defaultValue: UnitPoint? { nil } }
private enum _PreservesVelocityKey: TransactionKey { static var defaultValue: Bool { false } }

extension Transaction {
    /// The value for `key`, or its default.
    public subscript<K: TransactionKey>(key: K.Type) -> K.Value {
        get { _values[ObjectIdentifier(key)] as? K.Value ?? K.defaultValue }
        set { _values[ObjectIdentifier(key)] = newValue }
    }

    public var dismissBehavior: DismissBehavior {
        get { self[_DismissBehaviorKey.self] }
        set { self[_DismissBehaviorKey.self] = newValue }
    }

    public var tracksVelocity: Bool {
        get { self[_TracksVelocityKey.self] }
        set { self[_TracksVelocityKey.self] = newValue }
    }

    public var scrollTargetAnchor: UnitPoint? {
        get { self[_ScrollTargetAnchorKey.self] }
        set { self[_ScrollTargetAnchorKey.self] = newValue }
    }

    public var scrollPositionUpdatePreservesVelocity: Bool {
        get { self[_PreservesVelocityKey.self] }
        set { self[_PreservesVelocityKey.self] = newValue }
    }

    /// Runs `completion` once the transaction's changes are applied. AndroidKit doesn't animate them, so that is
    /// on the next turn of the main run loop.
    public mutating func addAnimationCompletion(criteria: AnimationCompletionCriteria = .logicallyComplete, _ completion: @escaping () -> Void) {
        nonisolated(unsafe) let completion = completion
        DispatchQueue.main.async { completion() }
    }
}

/// Runs `body` with `value` set at `keyPath` in its transaction.
@discardableResult
public func withTransaction<R, V>(_ keyPath: WritableKeyPath<Transaction, V>, _ value: V, _ body: () throws -> R) rethrows -> R {
    var transaction = Transaction()
    transaction[keyPath: keyPath] = value
    return try withTransaction(transaction, body)
}

extension View {
    /// Changes the transaction of state changes that change `value`. AndroidKit applies changes without animating.
    public func transaction(value: some Equatable, _ transform: @escaping (inout Transaction) -> Void) -> some View { self }

    /// Changes the transaction of the changes the modifiers in `body` make. `body` gets this view, to modify.
    public func transaction<V: View>(_ transform: @escaping (inout Transaction) -> Void,
                                     @ViewBuilder body: (PlaceholderContentView<Self>) -> V) -> some View {
        body(PlaceholderContentView(content: self))
    }

    /// Shows the content for the first phase. Phase changes are animated on iOS; AndroidKit doesn't animate, and
    /// a cycle of phases ends back at the first one, so the first one is what shows.
    public func phaseAnimator<Phase: Equatable, Content: View>(_ phases: some Sequence<Phase>,
                                                              @ViewBuilder content: @escaping (PlaceholderContentView<Self>, Phase) -> Content,
                                                              animation: @escaping (Phase) -> Animation? = { _ in .default }) -> some View {
        _PhaseContent(first: Array(phases).first, content: { content(PlaceholderContentView(content: self), $0) })
    }

    public func phaseAnimator<Phase: Equatable, Content: View>(_ phases: some Sequence<Phase>, trigger: some Equatable,
                                                              @ViewBuilder content: @escaping (PlaceholderContentView<Self>, Phase) -> Content,
                                                              animation: @escaping (Phase) -> Animation? = { _ in .default }) -> some View {
        _PhaseContent(first: Array(phases).first, content: { content(PlaceholderContentView(content: self), $0) })
    }
}

struct _PhaseContent<Phase, Content: View>: View {
    let first: Phase?
    let content: (Phase) -> Content

    var body: some View {
        if let first { content(first) }
    }
}

// MARK: - Accessibility

extension View {
    public func accessibilityHint(_ hint: Text, isEnabled: Bool) -> some View {
        _accessibility { if isEnabled { $0.hint = hint.plainString(in: $1) } }
    }
    public func accessibilityHint(_ hintKey: LocalizedStringKey, isEnabled: Bool) -> some View { accessibilityHint(Text(hintKey), isEnabled: isEnabled) }
    @_disfavoredOverload
    public func accessibilityHint(_ hint: LocalizedStringResource, isEnabled: Bool) -> some View { accessibilityHint(Text(hint), isEnabled: isEnabled) }
    @_disfavoredOverload
    public func accessibilityHint<S: StringProtocol>(_ hint: S, isEnabled: Bool) -> some View { accessibilityHint(Text(hint), isEnabled: isEnabled) }

    public func accessibilityValue(_ valueDescription: Text, isEnabled: Bool) -> some View {
        _accessibility { if isEnabled { $0.value = valueDescription.plainString(in: $1) } }
    }
    public func accessibilityValue(_ valueKey: LocalizedStringKey, isEnabled: Bool) -> some View { accessibilityValue(Text(valueKey), isEnabled: isEnabled) }
    @_disfavoredOverload
    public func accessibilityValue(_ valueResource: LocalizedStringResource, isEnabled: Bool) -> some View {
        accessibilityValue(Text(valueResource), isEnabled: isEnabled)
    }
    @_disfavoredOverload
    public func accessibilityValue<S: StringProtocol>(_ value: S, isEnabled: Bool) -> some View { accessibilityValue(Text(value), isEnabled: isEnabled) }

    /// Other names for voice control. Android's voice access uses the label.
    public func accessibilityInputLabels(_ inputLabels: [Text], isEnabled: Bool) -> some View { self }
    public func accessibilityInputLabels(_ inputLabelKeys: [LocalizedStringKey], isEnabled: Bool) -> some View { self }
    @_disfavoredOverload
    public func accessibilityInputLabels<S: StringProtocol>(_ inputLabels: [S], isEnabled: Bool) -> some View { self }

    /// Where a double tap lands. TalkBack activates the view's center or its click action.
    public func accessibilityActivationPoint(_ activationPoint: CGPoint) -> some View { self }
    public func accessibilityActivationPoint(_ activationPoint: UnitPoint) -> some View { self }
    public func accessibilityActivationPoint(_ activationPoint: CGPoint, isEnabled: Bool) -> some View { self }
    public func accessibilityActivationPoint(_ activationPoint: UnitPoint, isEnabled: Bool) -> some View { self }

    /// What VoiceOver says after a three-finger scroll. TalkBack announces scrolling itself.
    public func accessibilityScrollStatus(_ status: Text, isEnabled: Bool = true) -> some View { self }
    public func accessibilityScrollStatus(_ statusKey: LocalizedStringKey, isEnabled: Bool = true) -> some View { self }
    @_disfavoredOverload
    public func accessibilityScrollStatus(_ status: some StringProtocol, isEnabled: Bool = true) -> some View { self }
    public func accessibilityScrollStatus(_ status: LocalizedStringResource, isEnabled: Bool = true) -> some View { self }
}

// MARK: - Gestures

extension View {
    /// Adds a gesture while `isEnabled`.
    public func gesture<T: Gesture>(_ gesture: T, isEnabled: Bool) -> some View {
        modifier(_GestureModifier { isEnabled ? _recognizers(for: gesture) { _, _ in } : [] })
    }

    /// Adds a named gesture while `isEnabled`. The name is for other gestures to refer to on iOS.
    public func gesture<T: Gesture>(_ gesture: T, name: String, isEnabled: Bool = true) -> some View {
        self.gesture(gesture, isEnabled: isEnabled)
    }

    public func highPriorityGesture<T: Gesture>(_ gesture: T, isEnabled: Bool) -> some View { self.gesture(gesture, isEnabled: isEnabled) }
    public func highPriorityGesture<T: Gesture>(_ gesture: T, name: String, isEnabled: Bool = true) -> some View {
        self.gesture(gesture, isEnabled: isEnabled)
    }

    /// Adds a gesture that recognizes along with the others, while `isEnabled`.
    public func simultaneousGesture<T: Gesture>(_ gesture: T, isEnabled: Bool) -> some View {
        modifier(_GestureModifier {
            guard isEnabled else { return [] }
            let recognizers = _recognizers(for: gesture) { _, _ in }
            for recognizer in recognizers { recognizer.delegate = _SimultaneousGestureDelegate.shared }
            return recognizers
        })
    }

    public func simultaneousGesture<T: Gesture>(_ gesture: T, name: String, isEnabled: Bool = true) -> some View {
        simultaneousGesture(gesture, isEnabled: isEnabled)
    }

    /// Runs `action` after a long press; `pressing` hears when the press starts and ends.
    @available(*, deprecated, message: "use onLongPressGesture(minimumDuration:maximumDistance:perform:onPressingChanged:) instead.")
    public func onLongPressGesture(minimumDuration: Double = 0.5, maximumDistance: CGFloat = 10, pressing: ((Bool) -> Void)? = nil,
                                   perform action: @escaping () -> Void) -> some View {
        onLongPressGesture(minimumDuration: minimumDuration, maximumDistance: maximumDistance, perform: action, onPressingChanged: pressing)
    }

    /// Runs `action` while a pointer moves into and out of the view: a mouse or a stylus hovering on Android.
    public func onHover(perform action: @escaping (Bool) -> Void) -> some View {
        modifier(_GestureModifier {
            [UIHoverGestureRecognizer { recognizer in
                switch recognizer.state {
                case .began: action(true)
                case .ended, .cancelled, .failed: action(false)
                default: break
                }
            }]
        })
    }
}

// MARK: - Tasks

extension View {
    /// Runs `action` in a task while the view is on screen. The name labels the task for debugging.
    @_disfavoredOverload
    public func task(name: String? = nil, priority: TaskPriority = .userInitiated, file: String = #fileID, line: Int = #line,
                     _ action: sending @escaping @isolated(any) () async -> Void) -> some View {
        nonisolated(unsafe) let action = action
        return modifier(_TaskModifier(id: nil, priority: priority, action: { await action() }))
    }

    /// Runs `action` in a task, made again whenever `id` changes.
    @_disfavoredOverload
    public func task<T: Equatable>(id value: T, name: String? = nil, priority: TaskPriority = .userInitiated, file: String = #fileID, line: Int = #line,
                                   _ action: sending @escaping @isolated(any) () async -> Void) -> some View {
        nonisolated(unsafe) let action = action
        return modifier(_TaskModifier(id: AnyHashable(EquatableBox(value)), priority: priority, action: { await action() }))
    }

    /// Runs `action` in a task that prefers `taskExecutor`.
    public func task(name: String? = nil, executorPreference taskExecutor: any TaskExecutor, priority: TaskPriority = .userInitiated,
                     file: String = #fileID, line: Int = #line, action: sending @escaping @isolated(any) () async -> Void) -> some View {
        nonisolated(unsafe) let action = action
        let executor = taskExecutor
        return modifier(_TaskModifier(id: nil, priority: priority, action: {
            await withTaskExecutorPreference(executor) { await action() }
        }))
    }

    public func task<T: Equatable>(id value: T, name: String? = nil, executorPreference taskExecutor: any TaskExecutor,
                                   priority: TaskPriority = .userInitiated, file: String = #fileID, line: Int = #line,
                                   _ action: sending @escaping @isolated(any) () async -> Void) -> some View {
        nonisolated(unsafe) let action = action
        let executor = taskExecutor
        return modifier(_TaskModifier(id: AnyHashable(EquatableBox(value)), priority: priority, action: {
            await withTaskExecutorPreference(executor) { await action() }
        }))
    }
}

// MARK: - Preferences and layout

extension View {
    /// Shows a view made from the value of `key` in front of this one.
    @_disfavoredOverload
    public func overlayPreferenceValue<Key: PreferenceKey, T: View>(_ key: Key.Type = Key.self,
                                                                   @ViewBuilder _ transform: @escaping (Key.Value) -> T) -> some View {
        overlayPreferenceValue(key, alignment: .center, transform)
    }

    /// Shows a view made from the value of `key` behind this one.
    @_disfavoredOverload
    public func backgroundPreferenceValue<Key: PreferenceKey, T: View>(_ key: Key.Type = Key.self,
                                                                      @ViewBuilder _ transform: @escaping (Key.Value) -> T) -> some View {
        backgroundPreferenceValue(key, alignment: .center, transform)
    }

    /// Sets `key` to a value made from an anchor in this view, such as its bounds. The anchor is in window
    /// coordinates.
    public func anchorPreference<A, K: PreferenceKey>(key _: K.Type = K.self, value: Anchor<A>.Source,
                                                       transform: @escaping (Anchor<A>) -> K.Value) -> some View {
        background(GeometryReader { proxy in
            Color.clear.preference(key: K.self, value: transform(Anchor(value: value.resolve(proxy.frame(in: .global)))))
        })
    }

    /// Changes `key` with an anchor in this view. The anchor is in window coordinates.
    public func transformAnchorPreference<A, K: PreferenceKey>(key _: K.Type = K.self, value: Anchor<A>.Source,
                                                                transform: @escaping (inout K.Value, Anchor<A>) -> Void) -> some View {
        background(GeometryReader { proxy in
            Color.clear.transformPreference(K.self) { transform(&$0, Anchor(value: value.resolve(proxy.frame(in: .global)))) }
        })
    }

    /// Lets the view extend into the safe area. The alignment, for the part outside it, is ignored.
    public func ignoresSafeArea(_ regions: SafeAreaRegions = .all, edges: Edge.Set = .all, alignment: Alignment?) -> some View {
        ignoresSafeArea(regions, edges: edges)
    }

    /// Keeps the `onSubmit` actions around this view from running for submissions inside it.
    public func submitScope(_ isBlocking: Bool = true) -> some View {
        transformEnvironment(\.onSubmit) { if isBlocking { $0 = [] } }
    }
}

// MARK: - Values with no Android effect

/// Whether choosing a menu item closes the menu.
public struct MenuActionDismissBehavior: Equatable, Sendable {
    let raw: Int
    public static let automatic = MenuActionDismissBehavior(raw: 0)
    public static let enabled = MenuActionDismissBehavior(raw: 1)
    public static let disabled = MenuActionDismissBehavior(raw: 2)
}

extension View {
    /// Whether choosing a menu item closes the menu. Android's popup menus always close.
    public func menuActionDismissBehavior(_ behavior: MenuActionDismissBehavior) -> some View { self }

    /// Flashes the indicators of the scroll views inside when they first show, when `onAppear` is true.
    public func scrollIndicatorsFlash(onAppear: Bool) -> some View {
        transformEnvironment(\._scrollIndicatorsFlash) { $0.onAppear = onAppear }
    }

    /// Flashes the indicators of the scroll views inside each time `value` changes.
    public func scrollIndicatorsFlash(trigger value: some Equatable) -> some View {
        transformEnvironment(\._scrollIndicatorsFlash) { $0.trigger = _ScrollFlashTrigger(value) }
    }

    /// Marks content a widget redraws when its data is stale. AndroidKit's widgets don't dim it.
    public func invalidatableContent(_ invalidatable: Bool = true) -> some View { self }

    /// Whether a list row can be selected.
    public func selectionDisabled(_ isDisabled: Bool = true) -> some View { self }

    /// The section index of a list. AndroidKit's lists show no index.
    public func listSectionIndexVisibility(_ visibility: Visibility) -> some View { self }
    public func sectionIndexLabel(_ label: Text?) -> some View { self }
    @_disfavoredOverload
    public func sectionIndexLabel<S: StringProtocol>(_ label: S?) -> some View { self }
    public func listSectionSeparatorTint(_ color: Color?, edges: VerticalEdge.Set = .all) -> some View { self }
    public func listSectionMargins(_ edges: Edge.Set = .all, _ length: CGFloat?) -> some View { self }

    /// Flips the view in right-to-left layouts. AndroidKit lays views out by the layout direction already.
    public func layoutDirectionBehavior(_ behavior: LayoutDirectionBehavior) -> some View { self }

    /// The session `AsyncImage` loads with. AndroidKit's `AsyncImage` uses the shared session.
    public func asyncImageURLSession(_ urlSession: URLSession) -> some View { self }

    /// Gives the view an item for drag and drop on iPadOS pointer interactions.
    public func itemProvider(_ action: Optional<() -> NSItemProvider?>) -> some View { self }
}

// MARK: - Menus

extension Menu where Label == Text {
    /// A menu whose tap runs `primaryAction`; a long press opens the menu.
    public init(_ titleKey: LocalizedStringKey, @ViewBuilder content: () -> Content, primaryAction: @escaping () -> Void) {
        self.init(content: content, label: { Text(titleKey) }, primaryAction: primaryAction)
    }
    @_disfavoredOverload
    public init(_ titleResource: LocalizedStringResource, @ViewBuilder content: () -> Content, primaryAction: @escaping () -> Void) {
        self.init(content: content, label: { Text(titleResource) }, primaryAction: primaryAction)
    }
    @_disfavoredOverload
    public init<S: StringProtocol>(_ title: S, @ViewBuilder content: () -> Content, primaryAction: @escaping () -> Void) {
        self.init(content: content, label: { Text(title) }, primaryAction: primaryAction)
    }
}

extension Menu where Label == SwiftUI.Label<Text, Image> {
    public init(_ titleKey: LocalizedStringKey, systemImage: String, @ViewBuilder content: () -> Content, primaryAction: @escaping () -> Void) {
        self.init(content: content, label: { SwiftUI.Label(titleKey, systemImage: systemImage) }, primaryAction: primaryAction)
    }
    @_disfavoredOverload
    public init(_ titleResource: LocalizedStringResource, systemImage: String, @ViewBuilder content: () -> Content,
                primaryAction: @escaping () -> Void) {
        self.init(content: content, label: { SwiftUI.Label { Text(titleResource) } icon: { Image(systemName: systemImage) } },
                  primaryAction: primaryAction)
    }

    /// A menu labelled with a title and an image from the asset catalog.
    public init(_ titleKey: LocalizedStringKey, image: ImageResource, @ViewBuilder content: () -> Content) {
        self.init(content: content) { SwiftUI.Label { Text(titleKey) } icon: { Image(image) } }
    }
    @_disfavoredOverload
    public init(_ titleResource: LocalizedStringResource, image: ImageResource, @ViewBuilder content: () -> Content) {
        self.init(content: content) { SwiftUI.Label { Text(titleResource) } icon: { Image(image) } }
    }
    @_disfavoredOverload
    public init<S: StringProtocol>(_ title: S, image: ImageResource, @ViewBuilder content: () -> Content) {
        self.init(content: content) { SwiftUI.Label { Text(title) } icon: { Image(image) } }
    }
    public init(_ titleKey: LocalizedStringKey, image: ImageResource, @ViewBuilder content: () -> Content, primaryAction: @escaping () -> Void) {
        self.init(content: content, label: { SwiftUI.Label { Text(titleKey) } icon: { Image(image) } }, primaryAction: primaryAction)
    }
    @_disfavoredOverload
    public init(_ titleResource: LocalizedStringResource, image: ImageResource, @ViewBuilder content: () -> Content,
                primaryAction: @escaping () -> Void) {
        self.init(content: content, label: { SwiftUI.Label { Text(titleResource) } icon: { Image(image) } }, primaryAction: primaryAction)
    }
}

// MARK: - Modifier forms on ViewModifier

extension ViewModifier {
    /// Animates the modifier's changes on iOS; AndroidKit applies them at once.
    public func animation(_ animation: Animation?) -> some ViewModifier { self }
    /// Changes the transaction of the modifier's changes; AndroidKit applies them without animating.
    public func transaction(_ transform: @escaping (inout Transaction) -> Void) -> some ViewModifier { self }
}
