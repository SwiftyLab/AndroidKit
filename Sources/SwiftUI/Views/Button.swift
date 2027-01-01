// Button and button styles: a UIControl whose content is the style's body for the label.
import UIKit

/// What a button is for; destructive and cancel buttons look different in alerts and menus.
public struct ButtonRole: Equatable, Sendable {
    let rawValue: Int
    public static let destructive = ButtonRole(rawValue: 1)
    public static let cancel = ButtonRole(rawValue: 2)
    public static let confirm = ButtonRole(rawValue: 3)
    public static let close = ButtonRole(rawValue: 4)
}

/// A control that runs an action when tapped.
public struct Button<Label: View>: View, _PrimitiveView {
    let action: @MainActor () -> Void
    let label: Label
    let role: ButtonRole?

    public init(action: @escaping @MainActor () -> Void, @ViewBuilder label: () -> Label) {
        self.action = action
        self.label = label()
        role = nil
    }

    public init(role: ButtonRole?, action: @escaping @MainActor () -> Void, @ViewBuilder label: () -> Label) {
        self.action = action
        self.label = label()
        self.role = role
    }

    public typealias Body = Never
    func _makeNode() -> ViewNode { ButtonNode() }
}

extension Button where Label == Text {
    public init(_ titleKey: LocalizedStringKey, action: @escaping @MainActor () -> Void) {
        self.init(action: action) { Text(titleKey) }
    }

    @_disfavoredOverload
    public init<S: StringProtocol>(_ title: S, action: @escaping @MainActor () -> Void) {
        self.init(action: action) { Text(title) }
    }

    public init(_ titleKey: LocalizedStringKey, role: ButtonRole?, action: @escaping @MainActor () -> Void) {
        self.init(role: role, action: action) { Text(titleKey) }
    }

    @_disfavoredOverload
    public init<S: StringProtocol>(_ title: S, role: ButtonRole?, action: @escaping @MainActor () -> Void) {
        self.init(role: role, action: action) { Text(title) }
    }
}

extension Button where Label == Text {
    /// A button labelled for its role (iOS 26): Cancel, Close, Done or Delete. iOS may show a symbol instead.
    public init(role: ButtonRole, action: @escaping @MainActor () -> Void) {
        let title: String
        switch role {
        case .cancel: title = "Cancel"
        case .close: title = "Close"
        case .confirm: title = "Done"
        default: title = "Delete"
        }
        self.init(role: role, action: action) { Text(verbatim: title) }
    }
}

extension Button where Label == SwiftUI.Label<Text, Image> {
    public init(_ titleKey: LocalizedStringKey, systemImage: String, action: @escaping @MainActor () -> Void) {
        self.init(action: action) { SwiftUI.Label(titleKey, systemImage: systemImage) }
    }

    @_disfavoredOverload
    public init<S: StringProtocol>(_ title: S, systemImage: String, action: @escaping @MainActor () -> Void) {
        self.init(action: action) { SwiftUI.Label(title, systemImage: systemImage) }
    }

    public init(_ titleKey: LocalizedStringKey, systemImage: String, role: ButtonRole?, action: @escaping @MainActor () -> Void) {
        self.init(role: role, action: action) { SwiftUI.Label(titleKey, systemImage: systemImage) }
    }

    public init(_ titleKey: LocalizedStringKey, image: ImageResource, action: @escaping @MainActor () -> Void) {
        self.init(action: action) { SwiftUI.Label { Text(titleKey) } icon: { Image(image) } }
    }
}

extension Button where Label == PrimitiveButtonStyleConfiguration.Label {
    /// A button made from a primitive style's configuration.
    public init(_ configuration: PrimitiveButtonStyleConfiguration) {
        self.init(role: configuration.role, action: configuration.trigger) { configuration.label }
    }
}

// MARK: Styles

/// How a button looks: its body is made from the label and whether it's pressed.
@MainActor @preconcurrency
public protocol ButtonStyle {
    associatedtype Body: View
    typealias Configuration = ButtonStyleConfiguration
    @ViewBuilder func makeBody(configuration: Self.Configuration) -> Self.Body
}

/// What a button style gets.
public struct ButtonStyleConfiguration {
    /// The button's label.
    public struct Label: View, _PrimitiveView {
        let view: any View
        public typealias Body = Never
        func _makeNode() -> ViewNode { ContentNode() }
    }

    public let role: ButtonRole?
    public let label: ButtonStyleConfiguration.Label
    public let isPressed: Bool
}

extension ButtonStyleConfiguration.Label: _ContentProviding {
    var anyContent: any View { view }
}

/// A button style that also decides when the button triggers.
@MainActor @preconcurrency
public protocol PrimitiveButtonStyle {
    associatedtype Body: View
    typealias Configuration = PrimitiveButtonStyleConfiguration
    @ViewBuilder func makeBody(configuration: Self.Configuration) -> Self.Body
}

/// What a primitive button style gets.
public struct PrimitiveButtonStyleConfiguration {
    public struct Label: View, _PrimitiveView {
        let view: any View
        public typealias Body = Never
        func _makeNode() -> ViewNode { ContentNode() }
    }

    public let role: ButtonRole?
    public let label: PrimitiveButtonStyleConfiguration.Label
    let action: @MainActor () -> Void

    /// Runs the button's action.
    @preconcurrency @MainActor public func trigger() { action() }
}

extension PrimitiveButtonStyleConfiguration.Label: _ContentProviding {
    var anyContent: any View { view }
}

/// The default style: the label in the tint color, dimmed while pressed.
public struct DefaultButtonStyle: PrimitiveButtonStyle, _BuiltInButtonStyle {
    public init() {}
    public func makeBody(configuration: Configuration) -> some View { _builtInBody(configuration) }
    func _labelBody(configuration: ButtonStyleConfiguration) -> some View { _TintedLabel(configuration: configuration) }
}

/// One of the styles SwiftUI provides. They're primitive styles, as on iOS, so `.buttonStyle(.plain)` and the like
/// aren't ambiguous; each draws its label as a `ButtonStyle` would, so it can show presses.
protocol _BuiltInButtonStyle: PrimitiveButtonStyle {
    associatedtype _LabelBody: View
    @MainActor func _labelBody(configuration: ButtonStyleConfiguration) -> _LabelBody
}

/// A built-in style's look, as a `ButtonStyle`.
struct _BuiltInLabelStyle<Style: _BuiltInButtonStyle>: ButtonStyle {
    let style: Style
    func makeBody(configuration: Configuration) -> some View { style._labelBody(configuration: configuration) }
}

extension _BuiltInButtonStyle {
    @MainActor func _builtInBody(_ configuration: PrimitiveButtonStyleConfiguration) -> some View {
        Button(configuration).buttonStyle(_BuiltInLabelStyle(style: self))
    }

    var _anyLabelStyle: AnyButtonStyle { AnyButtonStyle(_BuiltInLabelStyle(style: self)) }
}

struct _TintedLabel: View {
    let configuration: ButtonStyleConfiguration
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.self) private var environment

    var body: some View {
        let color: Color = configuration.role == .destructive ? .red : Color(uiColor: environment.tintColor)
        // As on iOS, a foreground style set around the button wins over its tint, its role and its disabled look
        // (measured on an iOS 27 simulator).
        configuration.label
            .foregroundStyle(environment.foregroundStyle ?? AnyShapeStyle(isEnabled ? color : Color(uiColor: .tertiaryLabel)))
            .opacity(configuration.isPressed ? 0.2 : 1)
    }
}

/// The label as it is, dimmed while pressed.
public struct PlainButtonStyle: PrimitiveButtonStyle, _BuiltInButtonStyle {
    public init() {}
    public func makeBody(configuration: Configuration) -> some View { _builtInBody(configuration) }
    func _labelBody(configuration: ButtonStyleConfiguration) -> some View {
        configuration.label.opacity(configuration.isPressed ? 0.6 : 1)
    }
}

/// The label in the tint color, without a border.
public struct BorderlessButtonStyle: PrimitiveButtonStyle, _BuiltInButtonStyle {
    public init() {}
    public func makeBody(configuration: Configuration) -> some View { _builtInBody(configuration) }
    func _labelBody(configuration: ButtonStyleConfiguration) -> some View { _TintedLabel(configuration: configuration) }
}

/// The label on a tinted, rounded background.
public struct BorderedButtonStyle: PrimitiveButtonStyle, _BuiltInButtonStyle {
    public init() {}
    public func makeBody(configuration: Configuration) -> some View { _builtInBody(configuration) }
    func _labelBody(configuration: ButtonStyleConfiguration) -> some View {
        _BorderedLabel(configuration: configuration, prominent: false)
    }
}

/// The label in white on the tint color.
public struct BorderedProminentButtonStyle: PrimitiveButtonStyle, _BuiltInButtonStyle {
    public init() {}
    public func makeBody(configuration: Configuration) -> some View { _builtInBody(configuration) }
    func _labelBody(configuration: ButtonStyleConfiguration) -> some View {
        _BorderedLabel(configuration: configuration, prominent: true)
    }
}

/// iOS 26's glass button. AndroidKit draws it as a bordered button, as there's no glass material.
public struct GlassButtonStyle: PrimitiveButtonStyle, _BuiltInButtonStyle {
    public init() {}
    public init(_ glass: Glass) {}
    public func makeBody(configuration: Configuration) -> some View { _builtInBody(configuration) }
    func _labelBody(configuration: ButtonStyleConfiguration) -> some View {
        _BorderedLabel(configuration: configuration, prominent: false)
    }
}

/// iOS 26's prominent glass button, drawn as a bordered prominent button.
public struct GlassProminentButtonStyle: PrimitiveButtonStyle, _BuiltInButtonStyle {
    public init() {}
    public func makeBody(configuration: Configuration) -> some View { _builtInBody(configuration) }
    func _labelBody(configuration: ButtonStyleConfiguration) -> some View {
        _BorderedLabel(configuration: configuration, prominent: true)
    }
}

struct _BorderedLabel: View {
    let configuration: ButtonStyleConfiguration
    let prominent: Bool
    @Environment(\.self) private var environment

    var body: some View {
        let tint = Color(uiColor: configuration.role == .destructive ? .systemRed : environment.tintColor)
        // A foreground style set around the button colors its label, as on iOS; the background keeps the tint.
        configuration.label
            .foregroundStyle(environment.foregroundStyle ?? AnyShapeStyle(prominent ? Color.white : tint))
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .background(prominent ? tint : tint.opacity(0.15), in: RoundedRectangle(cornerRadius: 8))
            .opacity(configuration.isPressed ? 0.6 : 1)
    }
}

extension PrimitiveButtonStyle where Self == DefaultButtonStyle { public static var automatic: DefaultButtonStyle { .init() } }
extension PrimitiveButtonStyle where Self == PlainButtonStyle { public static var plain: PlainButtonStyle { .init() } }
extension PrimitiveButtonStyle where Self == BorderlessButtonStyle { public static var borderless: BorderlessButtonStyle { .init() } }
extension PrimitiveButtonStyle where Self == BorderedButtonStyle { public static var bordered: BorderedButtonStyle { .init() } }
extension PrimitiveButtonStyle where Self == BorderedProminentButtonStyle {
    public static var borderedProminent: BorderedProminentButtonStyle { .init() }
}
extension PrimitiveButtonStyle where Self == GlassButtonStyle {
    public static var glass: GlassButtonStyle { .init() }
    public static func glass(_ glass: Glass) -> GlassButtonStyle { .init(glass) }
}
extension PrimitiveButtonStyle where Self == GlassProminentButtonStyle {
    public static var glassProminent: GlassProminentButtonStyle { .init() }
}

/// A button style of any type, in the environment.
struct AnyButtonStyle: _SameValueComparable {
    let style: Any
    let makeBody: @MainActor (ButtonStyleConfiguration) -> any View
    init<S: ButtonStyle>(_ style: S) {
        self.style = style
        makeBody = { style.makeBody(configuration: $0) }
    }
    func _isSame(as other: Any) -> Bool {
        guard let other = other as? AnyButtonStyle else { return false }
        return SameValue.equal(style, other.style)
    }
}

struct AnyPrimitiveButtonStyle: _SameValueComparable {
    let style: Any
    let makeBody: @MainActor (PrimitiveButtonStyleConfiguration) -> any View
    init<S: PrimitiveButtonStyle>(_ style: S) {
        self.style = style
        makeBody = { style.makeBody(configuration: $0) }
    }
    func _isSame(as other: Any) -> Bool {
        guard let other = other as? AnyPrimitiveButtonStyle else { return false }
        return SameValue.equal(style, other.style)
    }
}

enum _ButtonStyleKey: EnvironmentKey { static var defaultValue: AnyButtonStyle? { nil } }
enum _PrimitiveButtonStyleKey: EnvironmentKey { static var defaultValue: AnyPrimitiveButtonStyle? { nil } }

extension EnvironmentValues {
    var buttonStyle: AnyButtonStyle? {
        get { self[_ButtonStyleKey.self] }
        set { self[_ButtonStyleKey.self] = newValue }
    }
    var primitiveButtonStyle: AnyPrimitiveButtonStyle? {
        get { self[_PrimitiveButtonStyleKey.self] }
        set { self[_PrimitiveButtonStyleKey.self] = newValue }
    }
}

extension View {
    /// The style of buttons inside.
    public func buttonStyle<S: ButtonStyle>(_ style: S) -> some View {
        modifier(_EnvironmentModifier {
            $0.buttonStyle = AnyButtonStyle(style)
            $0.primitiveButtonStyle = nil
        })
    }

    /// The style of buttons inside, deciding when they trigger.
    public func buttonStyle<S: PrimitiveButtonStyle>(_ style: S) -> some View {
        modifier(_EnvironmentModifier {
            if style is DefaultButtonStyle {
                $0.primitiveButtonStyle = nil
                $0.buttonStyle = nil
            } else if let builtIn = style as? any _BuiltInButtonStyle {
                $0.primitiveButtonStyle = nil
                $0.buttonStyle = builtIn._anyLabelStyle
            } else {
                $0.primitiveButtonStyle = AnyPrimitiveButtonStyle(style)
            }
        })
    }

    public func buttonBorderShape(_ shape: ButtonBorderShape) -> some View { self }

    /// Whether the buttons inside run their action again and again while held: `.enabled` runs it after half a
    /// second and then ten times a second until the finger lifts (a short tap still runs it once).
    public func buttonRepeatBehavior(_ behavior: ButtonRepeatBehavior) -> some View {
        environment(\._buttonRepeatBehavior, behavior)
    }
}

public struct ButtonBorderShape: Equatable, Sendable {
    let rawValue: Int
    public static let automatic = ButtonBorderShape(rawValue: 0)
    public static let capsule = ButtonBorderShape(rawValue: 1)
    public static let roundedRectangle = ButtonBorderShape(rawValue: 2)
    public static let circle = ButtonBorderShape(rawValue: 3)
    public static func roundedRectangle(radius: CGFloat) -> ButtonBorderShape { .roundedRectangle }
}

public struct ButtonRepeatBehavior: Hashable, Sendable {
    let rawValue: Int
    public static let automatic = ButtonRepeatBehavior(rawValue: 0)
    public static let enabled = ButtonRepeatBehavior(rawValue: 1)
    public static let disabled = ButtonRepeatBehavior(rawValue: 2)
}

// MARK: Node

/// The control a button's content goes in: it tracks touches and runs the action on a tap inside.
@MainActor final class _ButtonControl: UIControl {
    var onPressChange: ((Bool) -> Void)?

    override var isHighlighted: Bool {
        didSet { if isHighlighted != oldValue { onPressChange?(isHighlighted) } }
    }
}

protocol _ButtonProtocol {
    var anyLabel: any View { get }
    var anyAction: @MainActor () -> Void { get }
    var anyRole: ButtonRole? { get }
}

extension Button: _ButtonProtocol {
    var anyLabel: any View { label }
    var anyAction: @MainActor () -> Void { action }
    var anyRole: ButtonRole? { role }
}

@MainActor final class ButtonNode: SingleChildNode {
    let control = _ButtonControl()
    private var action: (@MainActor () -> Void)?
    private var isPressed = false
    private var button: (any _ButtonProtocol)?
    private var isPrimitive = false
    /// While a repeating button is held: the frames that run its action again, when the press began and how many
    /// times it has run.
    private var repeatLink: CADisplayLink?
    private var repeatStart: CFTimeInterval?
    private var repeatCount = 0

    override init() {
        super.init()
        control.addAction(UIAction { [weak self] _ in
            guard let self, !self.isPrimitive else { return }
            let repeated = self.repeatCount > 0
            self.stopRepeating()
            if !repeated { self.action?() }
        }, for: .touchUpInside)
        control.onPressChange = { [weak self] pressed in
            guard let self else { return }
            self.isPressed = pressed
            if pressed { self.startRepeating() } else if self.repeatLink != nil { self.repeatLink?.invalidate(); self.repeatLink = nil }
            self.invalidate()
        }
    }

    /// Runs the action after half a second held, then every tenth of a second, as iOS's repeating buttons do.
    private func startRepeating() {
        guard !isPrimitive, environment._buttonRepeatBehavior == .enabled, repeatLink == nil else { return }
        repeatStart = nil
        repeatCount = 0
        let link = CADisplayLink { [weak self] link in
            MainActor.assumeIsolated {
                guard let self else { return }
                let start = self.repeatStart ?? link.timestamp
                self.repeatStart = start
                let due = link.timestamp - start >= 0.5 + Double(self.repeatCount) * 0.1
                guard due, self.isPressed, self.environment.isEnabled else { return }
                self.repeatCount += 1
                self.action?()
            }
        }
        link.add(to: .main, forMode: .common)
        repeatLink = link
    }

    private func stopRepeating() {
        repeatLink?.invalidate()
        repeatLink = nil
        repeatCount = 0
    }

    override func update(_ view: any View) {
        let button = view as! any _ButtonProtocol
        self.button = button
        render()
    }

    override func rerender() {
        needsUpdate = false
        render()
    }

    private func render() {
        guard let button else { return }
        action = button.anyAction
        let content: any View
        if let primitive = environment.primitiveButtonStyle {
            // The style decides when to trigger, through a button of its own made with `Button(configuration)`.
            isPrimitive = true
            var inner = environment
            inner.primitiveButtonStyle = nil
            let configuration = PrimitiveButtonStyleConfiguration(
                role: button.anyRole, label: PrimitiveButtonStyleConfiguration.Label(view: button.anyLabel), action: button.anyAction)
            content = primitive.makeBody(configuration)._replacingEnvironment(inner)
        } else {
            isPrimitive = false
            let configuration = ButtonStyleConfiguration(
                role: button.anyRole, label: ButtonStyleConfiguration.Label(view: button.anyLabel), isPressed: isPressed)
            content = (environment.buttonStyle?.makeBody(configuration)) ?? _TintedLabel(configuration: configuration)
        }
        child = reconcile(child, with: content)
        updateKeyCommand(button)
        control.isEnabled = environment.isEnabled
        control.accessibilityTraits = .button
        control.isAccessibilityElement = true
        if control.accessibilityLabel == nil || control.accessibilityLabel?.isEmpty == true {
            control.accessibilityLabel = (button.anyLabel as? Text)?.plainString(in: environment)
        }
    }

    override func placeContent(in rect: CGRect, proposal: ProposedViewSize, container: UIView) {
        attach(control, to: container, rect: rect)
        child?.place(in: CGRect(origin: .zero, size: rect.size), proposal: proposal, container: control)
    }

    override func removeViews() { control.removeFromSuperview() }

    override func didUnmount() { host?.setKeyCommand(nil, for: self); stopRepeating() }

    /// The button's keyboard shortcut was typed: it acts as a tap does, unless it's disabled.
    func performShortcut() {
        guard isMounted, environment.isEnabled else { return }
        button?.anyAction()
    }

    override var layoutPriority: Double { 0 }
    override var spacerMinLength: CGFloat?? { nil }
}

extension View {
    /// This view with its whole environment replaced.
    func _replacingEnvironment(_ value: EnvironmentValues) -> some View {
        modifier(_EnvironmentModifier { $0 = value })
    }
}
