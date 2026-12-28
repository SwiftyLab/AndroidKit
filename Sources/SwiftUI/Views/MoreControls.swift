// Picker, Menu, Stepper, Slider, TextEditor, DisclosureGroup, ContentUnavailableView and @ScaledMetric.
import Symbols
import UIKit

enum _LabelsVisibilityKey: EnvironmentKey { static var defaultValue: Visibility { .automatic } }

extension EnvironmentValues {
    /// Whether controls inside show their labels: `.hidden` inside `labelsHidden()`. Custom toggle and other
    /// styles read it to lay out their own labels.
    public var labelsVisibility: Visibility {
        get { self[_LabelsVisibilityKey.self] }
        set { self[_LabelsVisibilityKey.self] = newValue }
    }

    var labelsHidden: Bool {
        get { labelsVisibility == .hidden }
        set { labelsVisibility = newValue ? .hidden : .automatic }
    }
}

extension View {
    /// Hides the labels of controls inside, such as pickers and steppers.
    public func labelsHidden() -> some View { environment(\.labelsHidden, true) }

    /// Shows or hides the labels of controls inside.
    public func labelsVisibility(_ visibility: Visibility) -> some View { environment(\.labelsVisibility, visibility) }
}

// MARK: Menus

/// A button that shows a menu of the buttons in its content. `menuStyle(_:)` sets how it looks.
public struct Menu<Label: View, Content: View>: View {
    let label: Label
    let content: Content
    let primaryAction: (@MainActor () -> Void)?

    public var body: some View {
        _StyledBody(configuration: MenuStyleConfiguration(label: .init(view: label), content: .init(view: content), primaryAction: primaryAction)) {
            _MenuControl(label: $0.label.view, content: $0.content.view, primaryAction: $0.primaryAction)
        }
    }

    public init(@ViewBuilder content: () -> Content, @ViewBuilder label: () -> Label) {
        self.content = content()
        self.label = label()
        primaryAction = nil
    }

    public init(@ViewBuilder content: () -> Content, @ViewBuilder label: () -> Label, primaryAction: @escaping @MainActor () -> Void) {
        self.content = content()
        self.label = label()
        self.primaryAction = primaryAction
    }
}

extension Menu where Label == Text {
    public init(_ titleKey: LocalizedStringKey, @ViewBuilder content: () -> Content) { self.init(content: content) { Text(titleKey) } }

    @_disfavoredOverload
    public init<S: StringProtocol>(_ title: S, @ViewBuilder content: () -> Content) { self.init(content: content) { Text(title) } }
}

extension Menu where Label == SwiftUI.Label<Text, Image> {
    public init(_ titleKey: LocalizedStringKey, systemImage: String, @ViewBuilder content: () -> Content) {
        self.init(content: content) { SwiftUI.Label(titleKey, systemImage: systemImage) }
    }
}

protocol _MenuProtocol {
    var anyLabel: any View { get }
    var anyContent: any View { get }
    var anyPrimaryAction: (@MainActor () -> Void)? { get }
}

extension Menu: _MenuProtocol {
    var anyLabel: any View { label }
    var anyContent: any View { content }
    var anyPrimaryAction: (@MainActor () -> Void)? { primaryAction }
}

extension Menu where Label == MenuStyleConfiguration.Label, Content == MenuStyleConfiguration.Content {
    /// The menu a style's configuration describes, in the default look: for styles that change only some of it.
    nonisolated public init(_ configuration: MenuStyleConfiguration) {
        label = configuration.label
        content = configuration.content
        primaryAction = configuration.primaryAction
    }
}

/// The button that opens a menu: the default look of `Menu`.
struct _MenuControl: View, _PrimitiveView, _MenuProtocol {
    let label: any View
    let content: any View
    let primaryAction: (@MainActor () -> Void)?
    typealias Body = Never
    func _makeNode() -> ViewNode { MenuNode() }
    var anyLabel: any View { label }
    var anyContent: any View { content }
    var anyPrimaryAction: (@MainActor () -> Void)? { primaryAction }
}

/// How menus look.
@MainActor @preconcurrency
public protocol MenuStyle {
    associatedtype Body: View
    typealias Configuration = MenuStyleConfiguration
    @ViewBuilder @MainActor @preconcurrency func makeBody(configuration: Self.Configuration) -> Self.Body
}

/// What a menu style gets: the menu's label and its content.
public struct MenuStyleConfiguration {
    @MainActor @preconcurrency public struct Label: _ConfigurationPart {
        let view: any View
        public typealias Body = Never
    }

    @MainActor @preconcurrency public struct Content: _ConfigurationPart {
        let view: any View
        public typealias Body = Never
    }

    let label: Label
    let content: Content
    let primaryAction: (@MainActor () -> Void)?
}

/// The platform's menu button.
nonisolated public struct DefaultMenuStyle: MenuStyle {
    nonisolated public init() {}
    public func makeBody(configuration: DefaultMenuStyle.Configuration) -> some View { Menu(configuration) }
}

/// A menu button with the look of the buttons around it (`buttonStyle(_:)`), as the default style does.
nonisolated public struct ButtonMenuStyle: MenuStyle {
    nonisolated public init() {}
    public func makeBody(configuration: ButtonMenuStyle.Configuration) -> some View { Menu(configuration) }
}

/// A menu button without a border: its label in the tint colour.
nonisolated public struct BorderlessButtonMenuStyle: MenuStyle {
    nonisolated public init() {}
    public func makeBody(configuration: BorderlessButtonMenuStyle.Configuration) -> some View {
        Menu(configuration).buttonStyle(.borderless)
    }
}

extension MenuStyle where Self == DefaultMenuStyle {
    @MainActor @preconcurrency public static var automatic: DefaultMenuStyle { .init() }
}

extension MenuStyle where Self == ButtonMenuStyle {
    nonisolated public static var button: ButtonMenuStyle { .init() }
}

extension MenuStyle where Self == BorderlessButtonMenuStyle {
    nonisolated public static var borderlessButton: BorderlessButtonMenuStyle { .init() }
}

extension View {
    /// Sets how menus inside look.
    public func menuStyle<S: MenuStyle>(_ style: S) -> some View {
        _controlStyle(_AnyControlStyle<MenuStyleConfiguration> { style.makeBody(configuration: $0) })
    }
    public func menuOrder(_ order: MenuOrder) -> some View { self }
    public func menuIndicator(_ visibility: Visibility) -> some View { self }
}

public enum MenuOrder: Sendable { case automatic, priority, fixed }

/// The UIKit menu for the buttons and menus in `content`.
@MainActor func makeMenu(_ title: String, _ content: any View, environment: EnvironmentValues, checked: AnyHashable? = nil) -> UIMenu {
    var elements: [UIMenuElement] = []
    for view in ViewInspection.flatten(content) {
        let view = ViewInspection.unmodified(view)
        if let menu = view as? any _MenuProtocol {
            elements.append(makeMenu(ViewInspection.text(in: menu.anyLabel, environment: environment) ?? "", menu.anyContent, environment: environment))
        } else if let button = view as? any _ButtonProtocol {
            let action = button.anyAction
            let item = UIAction(title: ViewInspection.text(in: button.anyLabel, environment: environment) ?? "",
                                image: ViewInspection.image(in: button.anyLabel, environment: environment),
                                attributes: button.anyRole == .destructive ? .destructive : []) { _ in MainActor.assumeIsolated { action() } }
            elements.append(item)
        } else if let section = view as? any _SectionProtocol {
            let parts = section.parts
            elements.append(UIMenu(title: ViewInspection.text(in: parts.header, environment: environment) ?? "", options: .displayInline,
                                   children: makeMenu("", parts.content, environment: environment).children))
        }
    }
    return UIMenu(title: title, children: elements)
}

/// The button a menu shows its label in.
@MainActor final class _MenuButton: UIButton {
    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        guard isUserInteractionEnabled, !isHidden, alpha > 0.01, self.point(inside: point, with: event) else { return nil }
        return self
    }
}

@MainActor final class MenuNode: SingleChildNode {
    let button = _MenuButton(type: .custom)

    override func update(_ view: any View) {
        let menu = view as! any _MenuProtocol
        var labelEnvironment = environment
        if labelEnvironment.foregroundStyle == nil { labelEnvironment.foregroundStyle = AnyShapeStyle(TintShapeStyle()) }
        child = reconcile(child, with: menu.anyLabel, environment: labelEnvironment)
        let content = menu.anyContent
        let environment = self.environment
        // The menu is made when it's opened, so it shows the buttons as they are then.
        button.menu = makeMenu("", content, environment: environment)
        button.showsMenuAsPrimaryAction = menu.anyPrimaryAction == nil
        button.isEnabled = environment.isEnabled
        if let primary = menu.anyPrimaryAction {
            button.removeTarget(nil, action: nil, for: .allEvents)
            button.addAction(UIAction { _ in MainActor.assumeIsolated { primary() } }, for: .touchUpInside)
        }
    }

    override func placeContent(in rect: CGRect, proposal: ProposedViewSize, container: UIView) {
        attach(button, to: container, rect: rect)
        host?.resetCursor(for: button)
        child?.place(in: CGRect(origin: .zero, size: rect.size), proposal: proposal, container: button)
    }

    override func removeViews() { button.removeFromSuperview() }
    override func layoutValue(_ key: ObjectIdentifier) -> Any? { nil }
}

// MARK: Picker

public protocol PickerStyle {}
public struct DefaultPickerStyle: PickerStyle { public init() {} }
public struct MenuPickerStyle: PickerStyle { public init() {} }
public struct SegmentedPickerStyle: PickerStyle { public init() {} }
public struct WheelPickerStyle: PickerStyle { public init() {} }
public struct InlinePickerStyle: PickerStyle { public init() {} }
public struct NavigationLinkPickerStyle: PickerStyle { public init() {} }
public struct PalettePickerStyle: PickerStyle { public init() {} }
extension PickerStyle where Self == DefaultPickerStyle { public static var automatic: DefaultPickerStyle { .init() } }
extension PickerStyle where Self == MenuPickerStyle { public static var menu: MenuPickerStyle { .init() } }
extension PickerStyle where Self == SegmentedPickerStyle { public static var segmented: SegmentedPickerStyle { .init() } }
extension PickerStyle where Self == WheelPickerStyle { public static var wheel: WheelPickerStyle { .init() } }
extension PickerStyle where Self == InlinePickerStyle { public static var inline: InlinePickerStyle { .init() } }
extension PickerStyle where Self == NavigationLinkPickerStyle { public static var navigationLink: NavigationLinkPickerStyle { .init() } }
extension PickerStyle where Self == PalettePickerStyle { public static var palette: PalettePickerStyle { .init() } }

enum _PickerSegmentedKey: EnvironmentKey { static var defaultValue: Bool { false } }

extension EnvironmentValues {
    var pickerIsSegmented: Bool {
        get { self[_PickerSegmentedKey.self] }
        set { self[_PickerSegmentedKey.self] = newValue }
    }
}

extension View {
    /// The picker style: segmented pickers show a segmented control; the others a menu.
    public func pickerStyle<S: PickerStyle>(_ style: S) -> some View {
        environment(\.pickerIsSegmented, style is SegmentedPickerStyle || style is PalettePickerStyle)
    }
}

/// A control for choosing one of the tagged views in its content.
public struct Picker<Label: View, SelectionValue: Hashable, Content: View>: View {
    let selection: Binding<SelectionValue>
    let label: Label
    let content: Content
    /// What the menu button shows for the selection, in place of the selected option's title.
    var currentValueLabel: (any View)? = nil
    @Environment(\.pickerIsSegmented) private var segmented
    @Environment(\.labelsHidden) private var labelsHidden
    @Environment(\.self) private var environment

    public init(selection: Binding<SelectionValue>, @ViewBuilder content: () -> Content, @ViewBuilder label: () -> Label) {
        self.selection = selection
        self.content = content()
        self.label = label()
    }

    /// The options: each tagged view's text, image and tag.
    private var options: [(title: String, image: UIImage?, tag: AnyHashable)] {
        ViewInspection.flatten(content).compactMap { view in
            guard let tag = Self.tag(of: view) else { return nil }
            return (ViewInspection.text(in: view, environment: environment) ?? "", ViewInspection.image(in: view, environment: environment), tag)
        }
    }

    /// A view's tag, from a `tag(_:)` on it or inside it.
    private static func tag(of view: any View) -> AnyHashable? {
        var view = view
        while let modified = view as? any _AnyModifiedContent {
            if let layout = modified._anyModifier as? _LayoutValueModifier, layout.key == ObjectIdentifier(_TagKey.self) {
                return (layout.value as? AnyHashable?) ?? nil
            }
            guard let content = modified._anyContent as? any View else { break }
            view = content
        }
        return nil
    }

    public var body: some View {
        let options = self.options
        let selected = AnyHashable(selection.wrappedValue)
        let binding = selection
        let select: (AnyHashable) -> Void = { tag in if let value = tag.base as? SelectionValue { binding.wrappedValue = value } }
        if segmented {
            _SegmentedControl(titles: options.map(\.title), images: options.map(\.image),
                              selectedIndex: options.firstIndex { $0.tag == selected } ?? -1) { select(options[$0].tag) }
        } else {
            HStack {
                if !labelsHidden, !(label is EmptyView) {
                    label
                    Spacer(minLength: 0)
                }
                Menu {
                    ForEach(options.indices, id: \.self) { index in
                        Button(options[index].title) { select(options[index].tag) }
                    }
                } label: {
                    HStack(spacing: 4) {
                        if let currentValueLabel {
                            AnyView(any: currentValueLabel)
                        } else {
                            Text(verbatim: options.first { $0.tag == selected }?.title ?? "")
                        }
                        Image(systemName: "chevron.up.chevron.down").imageScale(.small)
                    }
                }
            }
        }
    }
}

extension Picker where Label == Text {
    public init(_ titleKey: LocalizedStringKey, selection: Binding<SelectionValue>, @ViewBuilder content: () -> Content) {
        self.init(selection: selection, content: content) { Text(titleKey) }
    }

    @_disfavoredOverload
    public init<S: StringProtocol>(_ title: S, selection: Binding<SelectionValue>, @ViewBuilder content: () -> Content) {
        self.init(selection: selection, content: content) { Text(title) }
    }
}

struct _SegmentedControl: UIViewRepresentable {
    let titles: [String]
    let images: [UIImage?]
    let selectedIndex: Int
    let onSelect: (Int) -> Void

    final class Coordinator {
        var onSelect: (Int) -> Void = { _ in }
        var titles: [String] = []
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> UISegmentedControl {
        let control = UISegmentedControl(items: [])
        let coordinator = context.coordinator
        control.addAction(UIAction { [weak control] _ in
            guard let control, control.selectedSegmentIndex >= 0 else { return }
            coordinator.onSelect(control.selectedSegmentIndex)
        }, for: .valueChanged)
        return control
    }

    func updateUIView(_ control: UISegmentedControl, context: Context) {
        let coordinator = context.coordinator
        coordinator.onSelect = onSelect
        if coordinator.titles != titles || control.numberOfSegments != titles.count {
            coordinator.titles = titles
            control.removeAllSegments()
            for (index, title) in titles.enumerated() {
                if title.isEmpty, let image = images[index] {
                    control.insertSegment(with: image, at: index, animated: false)
                } else {
                    control.insertSegment(withTitle: title, at: index, animated: false)
                }
            }
        }
        if control.selectedSegmentIndex != selectedIndex { control.selectedSegmentIndex = selectedIndex }
        control.isEnabled = context.environment.isEnabled
    }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView: UISegmentedControl, context: Context) -> CGSize? {
        let ideal = uiView.sizeThatFits(.zero)
        guard let width = proposal.width, width.isFinite else { return ideal }
        return CGSize(width: width, height: ideal.height)
    }
}

// MARK: Stepper and Slider

/// A control that steps a value up and down.
public struct Stepper<Label: View>: View {
    let label: Label
    let onIncrement: (() -> Void)?
    let onDecrement: (() -> Void)?
    private let onEditingChanged: (Bool) -> Void
    let canIncrement: Bool
    let canDecrement: Bool
    @Environment(\.labelsHidden) private var labelsHidden

    public init(@ViewBuilder label: () -> Label, onIncrement: (() -> Void)?, onDecrement: (() -> Void)?, onEditingChanged: @escaping (Bool) -> Void = { _ in }) {
        self.label = label()
        self.onEditingChanged = onEditingChanged
        self.onIncrement = onIncrement
        self.onDecrement = onDecrement
        canIncrement = onIncrement != nil
        canDecrement = onDecrement != nil
    }

    public init<V: Strideable>(value: Binding<V>, in bounds: ClosedRange<V>, step: V.Stride = 1, @ViewBuilder label: () -> Label, onEditingChanged: @escaping (Bool) -> Void = { _ in }) {
        self.label = label()
        self.onEditingChanged = onEditingChanged
        onIncrement = { value.wrappedValue = min(bounds.upperBound, value.wrappedValue.advanced(by: step)) }
        onDecrement = { value.wrappedValue = max(bounds.lowerBound, value.wrappedValue.advanced(by: -step)) }
        canIncrement = value.wrappedValue < bounds.upperBound
        canDecrement = value.wrappedValue > bounds.lowerBound
    }

    public init<V: Strideable>(value: Binding<V>, step: V.Stride = 1, @ViewBuilder label: () -> Label, onEditingChanged: @escaping (Bool) -> Void = { _ in }) {
        self.label = label()
        self.onEditingChanged = onEditingChanged
        onIncrement = { value.wrappedValue = value.wrappedValue.advanced(by: step) }
        onDecrement = { value.wrappedValue = value.wrappedValue.advanced(by: -step) }
        canIncrement = true
        canDecrement = true
    }

    private func step(_ change: (() -> Void)?) {
        guard let change else { return }
        onEditingChanged(true)
        change()
        onEditingChanged(false)
    }

    public var body: some View {
        HStack {
            if !labelsHidden {
                label
                Spacer(minLength: 0)
            }
            HStack(spacing: 0) {
                Button { step(onDecrement) } label: { Image(systemName: "minus").frame(width: 44, height: 32) }
                    .disabled(!canDecrement)
                Divider().frame(height: 18)
                Button { step(onIncrement) } label: { Image(systemName: "plus").frame(width: 44, height: 32) }
                    .disabled(!canIncrement)
            }
            .background(Color(uiColor: .tertiarySystemFill))
            .clipShape(RoundedRectangle(cornerRadius: 8))
        }
    }
}


/// A control for choosing a value from a range by dragging, with optional labels at its two ends.
public struct Slider<Label: View, ValueLabel: View>: View {
    let value: Binding<Double>
    let bounds: ClosedRange<Double>
    var step: Double?
    let label: Label
    let minimumValueLabel: ValueLabel?
    let maximumValueLabel: ValueLabel?
    let onEditingChanged: (Bool) -> Void
    var currentValueLabel: (any View)? = nil
    /// The part of the range the thumb can reach, if smaller than `bounds`.
    var enabledBounds: ClosedRange<Double>? = nil
    /// Values the slider marks under its track, and snaps to when it has no step.
    var ticks: [Double] = []

    init<V: BinaryFloatingPoint>(value: Binding<V>, bounds: ClosedRange<V>, step: V.Stride?, label: Label, minimum: ValueLabel?,
                                 maximum: ValueLabel?, onEditingChanged: @escaping (Bool) -> Void) where V.Stride: BinaryFloatingPoint {
        self.value = Binding(get: { Double(value.wrappedValue) }, set: { value.wrappedValue = V($0) })
        self.bounds = Double(bounds.lowerBound)...Double(bounds.upperBound)
        self.step = step.map { Double($0) }
        self.label = label
        minimumValueLabel = minimum
        maximumValueLabel = maximum
        self.onEditingChanged = onEditingChanged
    }

    public var body: some View {
        VStack(spacing: 4) {
            if let currentValueLabel { AnyView(any: currentValueLabel).font(.caption).foregroundStyle(.secondary) }
            HStack(spacing: 8) {
                if let minimumValueLabel { minimumValueLabel }
                _SliderRepresentable(value: value, bounds: bounds, step: step, enabledBounds: enabledBounds, ticks: ticks,
                                     onEditingChanged: onEditingChanged)
                if let maximumValueLabel { maximumValueLabel }
            }
            if !ticks.isEmpty { _SliderTickMarks(ticks: ticks, bounds: bounds) }
        }
    }
}

extension Slider where Label == EmptyView, ValueLabel == EmptyView {
    public init<V: BinaryFloatingPoint>(value: Binding<V>, in bounds: ClosedRange<V> = 0...1, onEditingChanged: @escaping (Bool) -> Void = { _ in })
    where V.Stride: BinaryFloatingPoint {
        self.init(value: value, bounds: bounds, step: nil, label: EmptyView(), minimum: nil, maximum: nil, onEditingChanged: onEditingChanged)
    }

    public init<V: BinaryFloatingPoint>(value: Binding<V>, in bounds: ClosedRange<V>, step: V.Stride = 1,
                                        onEditingChanged: @escaping (Bool) -> Void = { _ in }) where V.Stride: BinaryFloatingPoint {
        self.init(value: value, bounds: bounds, step: step, label: EmptyView(), minimum: nil, maximum: nil, onEditingChanged: onEditingChanged)
    }
}

extension Slider where ValueLabel == EmptyView {
    public init<V: BinaryFloatingPoint>(value: Binding<V>, in bounds: ClosedRange<V> = 0...1, @ViewBuilder label: () -> Label,
                                        onEditingChanged: @escaping (Bool) -> Void = { _ in }) where V.Stride: BinaryFloatingPoint {
        self.init(value: value, bounds: bounds, step: nil, label: label(), minimum: nil, maximum: nil, onEditingChanged: onEditingChanged)
    }

    public init<V: BinaryFloatingPoint>(value: Binding<V>, in bounds: ClosedRange<V>, step: V.Stride = 1, @ViewBuilder label: () -> Label,
                                        onEditingChanged: @escaping (Bool) -> Void = { _ in }) where V.Stride: BinaryFloatingPoint {
        self.init(value: value, bounds: bounds, step: step, label: label(), minimum: nil, maximum: nil, onEditingChanged: onEditingChanged)
    }

    @available(*, deprecated, renamed: "Slider(value:in:label:onEditingChanged:)")
    @_disfavoredOverload
    public init<V: BinaryFloatingPoint>(value: Binding<V>, in bounds: ClosedRange<V> = 0...1, onEditingChanged: @escaping (Bool) -> Void = { _ in },
                                        @ViewBuilder label: () -> Label) where V.Stride: BinaryFloatingPoint {
        self.init(value: value, bounds: bounds, step: nil, label: label(), minimum: nil, maximum: nil, onEditingChanged: onEditingChanged)
    }

    @available(*, deprecated, renamed: "Slider(value:in:step:label:onEditingChanged:)")
    @_disfavoredOverload
    public init<V: BinaryFloatingPoint>(value: Binding<V>, in bounds: ClosedRange<V>, step: V.Stride = 1, onEditingChanged: @escaping (Bool) -> Void = { _ in },
                                        @ViewBuilder label: () -> Label) where V.Stride: BinaryFloatingPoint {
        self.init(value: value, bounds: bounds, step: step, label: label(), minimum: nil, maximum: nil, onEditingChanged: onEditingChanged)
    }
}

extension Slider {
    public init<V: BinaryFloatingPoint>(value: Binding<V>, in bounds: ClosedRange<V> = 0...1, @ViewBuilder label: () -> Label,
                                        @ViewBuilder minimumValueLabel: () -> ValueLabel, @ViewBuilder maximumValueLabel: () -> ValueLabel,
                                        onEditingChanged: @escaping (Bool) -> Void = { _ in }) where V.Stride: BinaryFloatingPoint {
        self.init(value: value, bounds: bounds, step: nil, label: label(), minimum: minimumValueLabel(), maximum: maximumValueLabel(),
                  onEditingChanged: onEditingChanged)
    }

    public init<V: BinaryFloatingPoint>(value: Binding<V>, in bounds: ClosedRange<V>, step: V.Stride = 1, @ViewBuilder label: () -> Label,
                                        @ViewBuilder minimumValueLabel: () -> ValueLabel, @ViewBuilder maximumValueLabel: () -> ValueLabel,
                                        onEditingChanged: @escaping (Bool) -> Void = { _ in }) where V.Stride: BinaryFloatingPoint {
        self.init(value: value, bounds: bounds, step: step, label: label(), minimum: minimumValueLabel(), maximum: maximumValueLabel(),
                  onEditingChanged: onEditingChanged)
    }

    @available(*, deprecated, renamed: "Slider(value:in:label:minimumValueLabel:maximumValueLabel:onEditingChanged:)")
    @_disfavoredOverload
    public init<V: BinaryFloatingPoint>(value: Binding<V>, in bounds: ClosedRange<V> = 0...1, onEditingChanged: @escaping (Bool) -> Void = { _ in },
                                        minimumValueLabel: ValueLabel, maximumValueLabel: ValueLabel, @ViewBuilder label: () -> Label)
    where V.Stride: BinaryFloatingPoint {
        self.init(value: value, bounds: bounds, step: nil, label: label(), minimum: minimumValueLabel, maximum: maximumValueLabel,
                  onEditingChanged: onEditingChanged)
    }

    @available(*, deprecated, renamed: "Slider(value:in:step:label:minimumValueLabel:maximumValueLabel:onEditingChanged:)")
    @_disfavoredOverload
    public init<V: BinaryFloatingPoint>(value: Binding<V>, in bounds: ClosedRange<V>, step: V.Stride = 1, onEditingChanged: @escaping (Bool) -> Void = { _ in },
                                        minimumValueLabel: ValueLabel, maximumValueLabel: ValueLabel, @ViewBuilder label: () -> Label)
    where V.Stride: BinaryFloatingPoint {
        self.init(value: value, bounds: bounds, step: step, label: label(), minimum: minimumValueLabel, maximum: maximumValueLabel,
                  onEditingChanged: onEditingChanged)
    }

    /// A slider whose thumb stays in `enabledBounds`, with a label for the current value over it. AndroidKit fills
    /// the track from the minimum whatever `neutralValue` is.
    @_disfavoredOverload
    public init<V: BinaryFloatingPoint>(value: Binding<V>, in bounds: ClosedRange<V> = 0...1, neutralValue: V? = nil,
                                        enabledBounds: ClosedRange<V>? = nil, @ViewBuilder label: () -> Label,
                                        @ViewBuilder currentValueLabel: () -> some View = { EmptyView() },
                                        @ViewBuilder minimumValueLabel: () -> ValueLabel = { EmptyView() },
                                        @ViewBuilder maximumValueLabel: () -> ValueLabel = { EmptyView() },
                                        onEditingChanged: @escaping (Bool) -> Void = { _ in }) where V.Stride: BinaryFloatingPoint {
        self.init(value: value, bounds: bounds, step: nil, label: label(), minimum: minimumValueLabel(), maximum: maximumValueLabel(),
                  onEditingChanged: onEditingChanged)
        let current = currentValueLabel()
        if !(current is EmptyView) { self.currentValueLabel = current }
        self.enabledBounds = enabledBounds.map { Double($0.lowerBound)...Double($0.upperBound) }
    }

    /// A slider with marks at its ticks' values, which it snaps to.
    @_disfavoredOverload
    public init<V: BinaryFloatingPoint>(value: Binding<V>, in bounds: ClosedRange<V> = 0...1, neutralValue: V? = nil, enabledBounds: ClosedRange<V>? = nil,
                   @ViewBuilder label: () -> Label, @ViewBuilder currentValueLabel: () -> some View = { EmptyView() },
                   @ViewBuilder minimumValueLabel: () -> ValueLabel = { EmptyView() },
                   @ViewBuilder maximumValueLabel: () -> ValueLabel = { EmptyView() },
                   @SliderTickBuilder<V> ticks: () -> some SliderTickContent, onEditingChanged: @escaping (Bool) -> Void = { _ in })
    where V.Stride: BinaryFloatingPoint {
        self.init(value: value, in: bounds, neutralValue: neutralValue, enabledBounds: enabledBounds, label: label,
                  currentValueLabel: currentValueLabel, minimumValueLabel: minimumValueLabel, maximumValueLabel: maximumValueLabel,
                  onEditingChanged: onEditingChanged)
        self.ticks = ticks()._tickValues.map { Double($0) }
    }

    /// A slider that moves in steps, with a mark at each step `tick` gives a tick for.
    @_disfavoredOverload
    public init<V: BinaryFloatingPoint>(value: Binding<V>, in bounds: ClosedRange<V>, step: V.Stride = 1, neutralValue: V? = nil,
                                        enabledBounds: ClosedRange<V>? = nil, @ViewBuilder label: () -> Label,
                                        @ViewBuilder currentValueLabel: () -> some View = { EmptyView() },
                                        @ViewBuilder minimumValueLabel: () -> ValueLabel = { EmptyView() },
                                        @ViewBuilder maximumValueLabel: () -> ValueLabel = { EmptyView() },
                                        tick: (V) -> SliderTick<V>? = { _ in nil },
                                        onEditingChanged: @escaping (Bool) -> Void = { _ in }) where V.Stride: BinaryFloatingPoint {
        self.init(value: value, in: bounds, neutralValue: neutralValue, enabledBounds: enabledBounds, label: label,
                  currentValueLabel: currentValueLabel, minimumValueLabel: minimumValueLabel, maximumValueLabel: maximumValueLabel,
                  onEditingChanged: onEditingChanged)
        self.step = Double(step)
        var marks: [Double] = []
        if step > 0 {
            var current = bounds.lowerBound
            while current <= bounds.upperBound && marks.count < 1000 {
                if let mark = tick(current) { marks.append(Double(mark.value)) }
                current = current.advanced(by: step)
            }
        }
        ticks = marks
    }
}

struct _SliderRepresentable: UIViewRepresentable {
    let value: Binding<Double>
    let bounds: ClosedRange<Double>
    let step: Double?
    var enabledBounds: ClosedRange<Double>? = nil
    var ticks: [Double] = []
    let onEditingChanged: (Bool) -> Void

    final class Coordinator {
        var parent: _SliderRepresentable?
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    /// `raw` moved to the nearest step or tick and into the enabled bounds.
    func snapped(_ raw: Double) -> Double {
        var value = raw
        if let step, step > 0 {
            value = bounds.lowerBound + ((value - bounds.lowerBound) / step).rounded() * step
        } else if let nearest = ticks.min(by: { abs($0 - raw) < abs($1 - raw) }) {
            value = nearest
        }
        if let enabledBounds { value = min(max(value, enabledBounds.lowerBound), enabledBounds.upperBound) }
        return min(max(value, bounds.lowerBound), bounds.upperBound)
    }

    func makeUIView(context: Context) -> UISlider {
        let slider = UISlider()
        let coordinator = context.coordinator
        slider.addAction(UIAction { [weak slider] _ in
            guard let slider, let parent = coordinator.parent else { return }
            parent.value.wrappedValue = parent.snapped(Double(slider.value))
        }, for: .valueChanged)
        slider.addAction(UIAction { _ in coordinator.parent?.onEditingChanged(true) }, for: .touchDown)
        slider.addAction(UIAction { _ in coordinator.parent?.onEditingChanged(false) }, for: [.touchUpInside, .touchUpOutside, .touchCancel])
        return slider
    }

    func updateUIView(_ slider: UISlider, context: Context) {
        context.coordinator.parent = self
        slider.minimumValue = Float(bounds.lowerBound)
        slider.maximumValue = Float(bounds.upperBound)
        if slider.value != Float(value.wrappedValue) { slider.value = Float(value.wrappedValue) }
        slider.isEnabled = context.environment.isEnabled
    }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView: UISlider, context: Context) -> CGSize? {
        CGSize(width: proposal.width.map { $0.isFinite ? $0 : 200 } ?? 200, height: max(uiView.intrinsicContentSize.height, 31))
    }
}

// MARK: TextEditor

/// Multiline, editable text.
public struct TextEditor: View {
    let text: Binding<String>
    let selection: Binding<TextSelection?>?
    public init(text: Binding<String>) { self.text = text; selection = nil }
    /// An editor whose selection follows `selection`, and moves when it's set.
    public init(text: Binding<String>, selection: Binding<TextSelection?>) {
        self.text = text
        self.selection = selection
    }
    public var body: some View { _TextViewRepresentable(text: text, selection: selection) }
}

struct _TextViewRepresentable: UIViewRepresentable {
    let text: Binding<String>
    var selection: Binding<TextSelection?>? = nil

    final class Coordinator: NSObject, UITextViewDelegate {
        var text: Binding<String>?
        var selection: Binding<TextSelection?>?
        func textViewDidChangeSelection(_ textView: UITextView) {
            guard let selection else { return }
            let value = TextSelection(_utf16Range: textView.selectedRange, in: textView.text ?? "")
            if selection.wrappedValue != value { selection.wrappedValue = value }
        }
        /// The `findNavigator(isPresented:)` binding around the editor, set false when the navigator closes.
        var findPresented: Binding<Bool>?
        func textViewDidChange(_ textView: UITextView) {
            if text?.wrappedValue != textView.text { text?.wrappedValue = textView.text ?? "" }
        }
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> _SwiftUITextView {
        let view = _SwiftUITextView()
        view.delegate = context.coordinator
        view.backgroundColor = nil
        let coordinator = context.coordinator
        view.onFindNavigatorEnd = { [weak coordinator] in
            guard let binding = coordinator?.findPresented, binding.wrappedValue else { return }
            binding.wrappedValue = false
        }
        return view
    }

    func updateUIView(_ view: _SwiftUITextView, context: Context) {
        context.coordinator.text = text
        context.coordinator.selection = selection
        if view.text != text.wrappedValue { view.text = text.wrappedValue }
        if let wanted = selection?.wrappedValue?._utf16Range(in: text.wrappedValue), view.selectedRange != wanted {
            view.selectedRange = wanted
        }
        let environment = context.environment
        view.font = (environment.font ?? .body).uiFont(compatibleWith: environment.traitCollection)
        view.isEditable = environment.isEnabled
        // Find and replace, as iOS's text editors have: on unless `findDisabled()`, without the replace row under
        // `replaceDisabled()`, and shown or closed by `findNavigator(isPresented:)`.
        view.replaceDisabled = environment._replaceDisabled
        view.isFindInteractionEnabled = !environment._findDisabled
        context.coordinator.findPresented = environment._findNavigatorPresented
        if let presented = environment._findNavigatorPresented {
            view.showFindNavigator(presented.wrappedValue)
        }
    }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView: _SwiftUITextView, context: Context) -> CGSize? {
        proposal.replacingUnspecifiedDimensions(by: CGSize(width: 200, height: 100))
    }
}

/// A text editor's text view: follows its find navigator, and turns off replacing for `replaceDisabled()`.
final class _SwiftUITextView: UITextView {
    var replaceDisabled = false
    var onFindNavigatorEnd: (() -> Void)?
    /// Whether the find navigator should show, once the view is in a window.
    private var wantsFindNavigator = false

    override var supportsTextReplacement: Bool { super.supportsTextReplacement && !replaceDisabled }

    override func findInteraction(_ interaction: UIFindInteraction, didEnd session: UIFindSession) {
        wantsFindNavigator = false
        onFindNavigatorEnd?()
    }

    func showFindNavigator(_ show: Bool) {
        wantsFindNavigator = show
        applyFindNavigator()
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        if window != nil { applyFindNavigator() }
    }

    private func applyFindNavigator() {
        guard let interaction = findInteraction else { return }
        if wantsFindNavigator, !interaction.isFindNavigatorVisible, window != nil {
            interaction.presentFindNavigator(showingReplace: !replaceDisabled && supportsTextReplacement)
        } else if !wantsFindNavigator, interaction.isFindNavigatorVisible {
            interaction.dismissFindNavigator()
        }
    }
}

extension View {
    public func scrollContentBackground(hidden: Bool) -> some View { self }
}

// MARK: Disclosure and empty states

/// A view that shows or hides its content when its label is tapped.
public struct DisclosureGroup<Label: View, Content: View>: View {
    let label: Label
    let content: () -> Content
    let binding: Binding<Bool>?
    @State private var expanded = false

    public init(@ViewBuilder content: @escaping () -> Content, @ViewBuilder label: () -> Label) {
        self.label = label()
        self.content = content
        binding = nil
    }

    public init(isExpanded: Binding<Bool>, @ViewBuilder content: @escaping () -> Content, @ViewBuilder label: () -> Label) {
        self.label = label()
        self.content = content
        binding = isExpanded
    }

    private var isExpanded: Binding<Bool> { binding ?? $expanded }

    public var body: some View {
        let configuration = DisclosureGroupStyleConfiguration(label: .init(view: label), content: .init(view: content()), isExpanded: isExpanded)
        _StyledBody(configuration: configuration) { AutomaticDisclosureGroupStyle().makeBody(configuration: $0) }
    }
}

extension DisclosureGroup where Label == Text {
    public init(_ titleKey: LocalizedStringKey, @ViewBuilder content: @escaping () -> Content) { self.init(content: content) { Text(titleKey) } }
}

/// A view for when there's nothing to show: a label, a description and actions.
public struct ContentUnavailableView<Label: View, Description: View, Actions: View>: View {
    let label: Label
    let description: Description
    let actions: Actions

    public init(@ViewBuilder label: () -> Label, @ViewBuilder description: () -> Description = { EmptyView() }, @ViewBuilder actions: () -> Actions = { EmptyView() }) {
        self.label = label()
        self.description = description()
        self.actions = actions()
    }

    public var body: some View {
        VStack(spacing: 12) {
            label.font(.title2.bold()).labelStyle(_VerticalLabelStyle())
            description.font(.callout).foregroundStyle(.secondary).multilineTextAlignment(.center)
            actions
        }
        .padding()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

extension ContentUnavailableView where Label == SwiftUI.Label<Text, Image>, Description == Text?, Actions == EmptyView {
    public init(_ titleKey: LocalizedStringKey, systemImage name: String, description: Text? = nil) {
        self.init(label: { SwiftUI.Label(titleKey, systemImage: name) }, description: { description })
    }
}

struct _VerticalLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        VStack(spacing: 8) {
            configuration.icon.font(.largeTitle).foregroundStyle(.secondary)
            configuration.title
        }
    }
}

// MARK: ScaledMetric

/// A number scaled with the Dynamic Type size, like text of a style.
@propertyWrapper
public struct ScaledMetric<Value: BinaryFloatingPoint>: DynamicProperty {
    let base: Value
    let textStyle: Font.TextStyle
    @Environment(\.dynamicTypeSize) private var size

    public init(wrappedValue: Value, relativeTo textStyle: Font.TextStyle = .body) {
        base = wrappedValue
        self.textStyle = textStyle
    }

    public init(wrappedValue: Value) {
        base = wrappedValue
        textStyle = .body
    }

    public var wrappedValue: Value {
        MainActor.assumeIsolated {
            let traits = UITraitCollection(preferredContentSizeCategory: size.category)
            return Value(UIFontMetrics(forTextStyle: textStyle.uiTextStyle).scaledValue(for: CGFloat(base), compatibleWith: traits))
        }
    }
}

// MARK: Namespaces and things AndroidKit accepts without effect

/// A namespace for `matchedGeometryEffect` ids.
@propertyWrapper
public struct Namespace: DynamicProperty {
    public struct ID: Hashable, Sendable {
        let raw: Int
    }

    @State private var id = ID(raw: Int.random(in: 0..<Int.max))
    public init() {}
    public var wrappedValue: ID { id }
}

extension View {
    /// Matches geometry between views in an animation: AndroidKit doesn't animate, so this does nothing.
    public func matchedGeometryEffect<ID: Hashable>(id: ID, in namespace: Namespace.ID, properties: MatchedGeometryProperties = .frame,
                                                    anchor: UnitPoint = .center, isSource: Bool = true) -> some View { self }

    /// Pull to refresh: AndroidKit doesn't show a refresh control yet. The views inside get the action as the
    /// `refresh` environment value, and can run it themselves.
    public func refreshable(action: @escaping @Sendable () async -> Void) -> some View {
        transformEnvironment(\.self) { $0._refresh = RefreshAction(action: action) }
    }


    /// Swipe actions on a list row: AndroidKit doesn't show them yet.
    public func swipeActions<T: View>(edge: HorizontalEdge = .trailing, allowsFullSwipe: Bool = true, @ViewBuilder content: () -> T) -> some View { self }
    /// As `swipeActions(edge:allowsFullSwipe:content:)`; as the actions aren't shown, `onPresentationChanged` isn't called.
    public func swipeActions(edge: HorizontalEdge = .trailing, allowsFullSwipe: Bool = true, @ViewBuilder content: () -> some View,
                             onPresentationChanged: @escaping (Bool) -> Void) -> some View { self }

    /// A context menu: AndroidKit doesn't show it yet.
    public func contextMenu<M: View>(@ViewBuilder menuItems: () -> M) -> some View { self }
    public func contextMenu<M: View, P: View>(@ViewBuilder menuItems: () -> M, @ViewBuilder preview: () -> P) -> some View { self }
    public func contextMenu<MenuItems: View>(_ contextMenu: ContextMenu<MenuItems>?) -> some View { self }

    /// Plays `feedback` with Android's haptics each time `trigger` changes.
    public func sensoryFeedback<T: Equatable>(_ feedback: SensoryFeedback, trigger: T) -> some View {
        sensoryFeedback(feedback, trigger: trigger) { _, _ in true }
    }
    public func keyboardShortcut(_ key: KeyEquivalent, modifiers: EventModifiers = .command) -> some View { self }
    public func keyboardShortcut(_ shortcut: KeyboardShortcut) -> some View { self }
    public func keyboardShortcut(_ key: KeyEquivalent, modifiers: EventModifiers = .command, localization: KeyboardShortcut.Localization) -> some View { self }
    /// A symbol effect while `isActive`: AndroidKit doesn't animate symbols yet.
    public func symbolEffect<T>(_ effect: T, options: SymbolEffectOptions = .default, isActive: Bool = true) -> some View
    where T: IndefiniteSymbolEffect, T: SymbolEffect { self }
    /// A symbol effect each time `value` changes: AndroidKit doesn't animate symbols yet.
    public func symbolEffect<T, U>(_ effect: T, options: SymbolEffectOptions = .default, value: U) -> some View
    where T: DiscreteSymbolEffect, T: SymbolEffect, U: Equatable { self }
}

public struct MatchedGeometryProperties: OptionSet, Sendable {
    public let rawValue: UInt32
    public init(rawValue: UInt32) { self.rawValue = rawValue }
    public static let position = MatchedGeometryProperties(rawValue: 1)
    public static let size = MatchedGeometryProperties(rawValue: 2)
    public static let frame: MatchedGeometryProperties = [.position, .size]
}

public struct SearchFieldPlacement: Sendable {
    let raw: Int
    public static let automatic = SearchFieldPlacement(raw: 0)
    public static let toolbar = SearchFieldPlacement(raw: 1)
    public static let sidebar = SearchFieldPlacement(raw: 2)
    public static let navigationBarDrawer = SearchFieldPlacement(raw: 3)
}

public struct SensoryFeedback: Sendable {
    let raw: Int
    public static let success = SensoryFeedback(raw: 0)
    public static let warning = SensoryFeedback(raw: 1)
    public static let error = SensoryFeedback(raw: 2)
    public static let selection = SensoryFeedback(raw: 3)
    public static let increase = SensoryFeedback(raw: 4)
    public static let decrease = SensoryFeedback(raw: 5)
    public static let start = SensoryFeedback(raw: 6)
    public static let stop = SensoryFeedback(raw: 7)
    public static let alignment = SensoryFeedback(raw: 8)
    public static let levelChange = SensoryFeedback(raw: 9)
    public static func impact(weight: Weight = .medium, intensity: Double = 1) -> SensoryFeedback { SensoryFeedback(raw: 10) }
    public struct Weight: Sendable {
        let raw: Int
        public static let light = Weight(raw: 0)
        public static let medium = Weight(raw: 1)
        public static let heavy = Weight(raw: 2)
    }
}

public struct KeyEquivalent: Sendable, ExpressibleByExtendedGraphemeClusterLiteral {
    public let character: Character
    public init(_ character: Character) { self.character = character }
    public init(extendedGraphemeClusterLiteral value: Character) { character = value }
    public static let `return` = KeyEquivalent("\r")
    public static let escape = KeyEquivalent("\u{1B}")
    public static let space = KeyEquivalent(" ")
    public static let tab = KeyEquivalent("\t")
}

public struct EventModifiers: OptionSet, Sendable {
    public let rawValue: Int
    public init(rawValue: Int) { self.rawValue = rawValue }
    public static let shift = EventModifiers(rawValue: 1)
    public static let control = EventModifiers(rawValue: 2)
    public static let option = EventModifiers(rawValue: 4)
    public static let command = EventModifiers(rawValue: 8)
}

public struct KeyboardShortcut: Sendable {
    public let key: KeyEquivalent
    public let modifiers: EventModifiers
    public var localization: KeyboardShortcut.Localization = .automatic
    public init(_ key: KeyEquivalent, modifiers: EventModifiers = .command) {
        self.key = key
        self.modifiers = modifiers
    }
    public static let defaultAction = KeyboardShortcut(.return, modifiers: [])
    public static let cancelAction = KeyboardShortcut(.escape, modifiers: [])
}
