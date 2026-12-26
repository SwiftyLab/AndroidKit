// Toggle, text fields, labels, progress views, dividers and links.
import UIKit

// MARK: Label

/// A title with an icon.
public struct Label<Title: View, Icon: View>: View {
    let title: Title
    let icon: Icon
    @Environment(\.labelStyle) private var style

    public init(@ViewBuilder title: () -> Title, @ViewBuilder icon: () -> Icon) {
        self.title = title()
        self.icon = icon()
    }

    public var body: some View {
        let configuration = LabelStyleConfiguration(title: .init(view: title), icon: .init(view: icon))
        AnyView(any: style?.makeBody(configuration) ?? DefaultLabelStyle().makeBody(configuration: configuration))
    }
}

extension Label where Title == Text, Icon == Image {
    public init(_ titleKey: LocalizedStringKey, systemImage name: String) {
        self.init(title: { Text(titleKey) }, icon: { Image(systemName: name) })
    }

    @_disfavoredOverload
    public init<S: StringProtocol>(_ title: S, systemImage name: String) {
        self.init(title: { Text(title) }, icon: { Image(systemName: name) })
    }

    public init(_ titleKey: LocalizedStringKey, image name: String) {
        self.init(title: { Text(titleKey) }, icon: { Image(name) })
    }

    @_disfavoredOverload
    public init<S: StringProtocol>(_ title: S, image name: String) {
        self.init(title: { Text(title) }, icon: { Image(name) })
    }
}

extension Label where Title == LabelStyleConfiguration.Title, Icon == LabelStyleConfiguration.Icon {
    public init(_ configuration: LabelStyleConfiguration) {
        self.init(title: { configuration.title }, icon: { configuration.icon })
    }
}

/// How a label looks.
@MainActor @preconcurrency
public protocol LabelStyle {
    associatedtype Body: View
    typealias Configuration = LabelStyleConfiguration
    @ViewBuilder func makeBody(configuration: Self.Configuration) -> Self.Body
}

/// What a label style gets.
public struct LabelStyleConfiguration {
    public struct Title: View, _PrimitiveView, _ContentProviding {
        let view: any View
        public typealias Body = Never
        func _makeNode() -> ViewNode { ContentNode() }
        var anyContent: any View { view }
    }

    public struct Icon: View, _PrimitiveView, _ContentProviding {
        let view: any View
        public typealias Body = Never
        func _makeNode() -> ViewNode { ContentNode() }
        var anyContent: any View { view }
    }

    public let title: Title
    public let icon: Icon
}

public struct DefaultLabelStyle: LabelStyle {
    public init() {}
    public func makeBody(configuration: Configuration) -> some View {
        _EnvironmentReader(transform: { environment in
            HStack(spacing: environment.labelIconToTitleSpacing ?? 6) {
                if let width = environment.labelReservedIconWidth {
                    configuration.icon.frame(minWidth: width)
                } else {
                    configuration.icon
                }
                configuration.title
            }
        })
    }
}

public struct TitleOnlyLabelStyle: LabelStyle {
    public init() {}
    public func makeBody(configuration: Configuration) -> some View { configuration.title }
}

public struct IconOnlyLabelStyle: LabelStyle {
    public init() {}
    public func makeBody(configuration: Configuration) -> some View { configuration.icon }
}

public struct TitleAndIconLabelStyle: LabelStyle {
    public init() {}
    public func makeBody(configuration: Configuration) -> some View { DefaultLabelStyle().makeBody(configuration: configuration) }
}

extension LabelStyle where Self == DefaultLabelStyle { public static var automatic: DefaultLabelStyle { .init() } }
extension LabelStyle where Self == TitleOnlyLabelStyle { public static var titleOnly: TitleOnlyLabelStyle { .init() } }
extension LabelStyle where Self == IconOnlyLabelStyle { public static var iconOnly: IconOnlyLabelStyle { .init() } }
extension LabelStyle where Self == TitleAndIconLabelStyle { public static var titleAndIcon: TitleAndIconLabelStyle { .init() } }

struct AnyLabelStyle {
    let makeBody: @MainActor (LabelStyleConfiguration) -> any View
    init<S: LabelStyle>(_ style: S) { makeBody = { style.makeBody(configuration: $0) } }
}

enum _LabelStyleKey: EnvironmentKey { static var defaultValue: AnyLabelStyle? { nil } }
enum _LabelSpacingKey: EnvironmentKey { static var defaultValue: CGFloat? { nil } }
enum _LabelIconWidthKey: EnvironmentKey { static var defaultValue: CGFloat? { nil } }

extension EnvironmentValues {
    public internal(set) var labelIconToTitleSpacing: CGFloat? {
        get { self[_LabelSpacingKey.self] }
        set { self[_LabelSpacingKey.self] = newValue }
    }
    public internal(set) var labelReservedIconWidth: CGFloat? {
        get { self[_LabelIconWidthKey.self] }
        set { self[_LabelIconWidthKey.self] = newValue }
    }
}

extension View {
    /// The space between the icon and the title of the labels inside.
    public func labelIconToTitleSpacing(_ value: CGFloat) -> some View { environment(\.labelIconToTitleSpacing, value) }

    /// The width the labels inside keep for their icons, so titles line up when icons differ in width.
    public func labelReservedIconWidth(_ value: CGFloat) -> some View { environment(\.labelReservedIconWidth, value) }
}

extension EnvironmentValues {
    var labelStyle: AnyLabelStyle? {
        get { self[_LabelStyleKey.self] }
        set { self[_LabelStyleKey.self] = newValue }
    }
}

extension View {
    /// The style of labels inside.
    public func labelStyle<S: LabelStyle>(_ style: S) -> some View {
        modifier(_EnvironmentModifier { $0.labelStyle = AnyLabelStyle(style) })
    }
}

// MARK: Toggle

/// A switch for a Boolean, with a label.
public struct Toggle<Label: View>: View {
    let isOn: Binding<Bool>
    let label: Label
    @Environment(\.toggleStyle) private var style

    public init(isOn: Binding<Bool>, @ViewBuilder label: () -> Label) {
        self.isOn = isOn
        self.label = label()
    }

    public var body: some View {
        let configuration = ToggleStyleConfiguration(label: .init(view: label), binding: isOn)
        AnyView(any: style?.makeBody(configuration) ?? DefaultToggleStyle().makeBody(configuration: configuration))
    }
}

extension Toggle where Label == Text {
    public init(_ titleKey: LocalizedStringKey, isOn: Binding<Bool>) { self.init(isOn: isOn) { Text(titleKey) } }

    @_disfavoredOverload
    public init<S: StringProtocol>(_ title: S, isOn: Binding<Bool>) { self.init(isOn: isOn) { Text(title) } }
}

extension Toggle where Label == ToggleStyleConfiguration.Label {
    public init(_ configuration: ToggleStyleConfiguration) { self.init(isOn: configuration.$isOn) { configuration.label } }
}

/// How a toggle looks.
@MainActor @preconcurrency
public protocol ToggleStyle {
    associatedtype Body: View
    typealias Configuration = ToggleStyleConfiguration
    @ViewBuilder func makeBody(configuration: Self.Configuration) -> Self.Body
}

/// What a toggle style gets.
public struct ToggleStyleConfiguration {
    public struct Label: View, _PrimitiveView, _ContentProviding {
        let view: any View
        public typealias Body = Never
        func _makeNode() -> ViewNode { ContentNode() }
        var anyContent: any View { view }
    }

    public let label: Label
    @Binding public var isOn: Bool
    public var isMixed: Bool { false }

    init(label: Label, binding: Binding<Bool>) {
        self.label = label
        _isOn = binding
    }
}

/// The label, then a switch at the trailing edge.
public struct SwitchToggleStyle: ToggleStyle {
    public init() {}
    public init(tint: Color) {}
    public func makeBody(configuration: Configuration) -> some View {
        HStack {
            configuration.label
            Spacer()
            _Switch(isOn: configuration.$isOn)
        }
    }
}

/// The toggle style toggles have when none is set: a switch.
public struct DefaultToggleStyle: ToggleStyle {
    public init() {}
    public func makeBody(configuration: Configuration) -> some View { SwitchToggleStyle().makeBody(configuration: configuration) }
}

/// The label as a button that toggles.
public struct ButtonToggleStyle: ToggleStyle {
    public init() {}
    public func makeBody(configuration: Configuration) -> some View {
        Button { configuration.isOn.toggle() } label: { configuration.label }
            .buttonStyle(configuration.isOn ? AnyButtonStyleBox.prominent : AnyButtonStyleBox.bordered)
    }
}

/// A style choice between two button styles, for `ButtonToggleStyle`.
struct AnyButtonStyleBox: ButtonStyle {
    let prominent: Bool
    static let prominent = AnyButtonStyleBox(prominent: true)
    static let bordered = AnyButtonStyleBox(prominent: false)
    func makeBody(configuration: Configuration) -> some View { _BorderedLabel(configuration: configuration, prominent: prominent) }
}

extension ToggleStyle where Self == DefaultToggleStyle {
    public static var automatic: DefaultToggleStyle { .init() }
}

extension ToggleStyle where Self == SwitchToggleStyle {
    public static var `switch`: SwitchToggleStyle { .init() }
}

extension ToggleStyle where Self == ButtonToggleStyle {
    public static var button: ButtonToggleStyle { .init() }
}

struct AnyToggleStyle {
    let makeBody: @MainActor (ToggleStyleConfiguration) -> any View
    init<S: ToggleStyle>(_ style: S) { makeBody = { style.makeBody(configuration: $0) } }
}

enum _ToggleStyleKey: EnvironmentKey { static var defaultValue: AnyToggleStyle? { nil } }

extension EnvironmentValues {
    var toggleStyle: AnyToggleStyle? {
        get { self[_ToggleStyleKey.self] }
        set { self[_ToggleStyleKey.self] = newValue }
    }
}

extension View {
    /// The style of toggles inside.
    public func toggleStyle<S: ToggleStyle>(_ style: S) -> some View {
        modifier(_EnvironmentModifier { $0.toggleStyle = AnyToggleStyle(style) })
    }
}

/// A UISwitch bound to a Boolean.
struct _Switch: UIViewRepresentable {
    let isOn: Binding<Bool>

    final class Coordinator {
        var isOn: Binding<Bool>
        init(isOn: Binding<Bool>) { self.isOn = isOn }
    }

    func makeCoordinator() -> Coordinator { Coordinator(isOn: isOn) }

    func makeUIView(context: Context) -> UISwitch {
        let control = UISwitch()
        let coordinator = context.coordinator
        control.addAction(UIAction { [weak control] _ in
            guard let control else { return }
            coordinator.isOn.wrappedValue = control.isOn
        }, for: .valueChanged)
        return control
    }

    func updateUIView(_ control: UISwitch, context: Context) {
        context.coordinator.isOn = isOn
        if control.isOn != isOn.wrappedValue { control.setOn(isOn.wrappedValue, animated: false) }
        control.isEnabled = context.environment.isEnabled
        if let tint = context.environment.tint { control.onTintColor = tint._resolve(in: context.environment).color }
    }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView: UISwitch, context: Context) -> CGSize? {
        uiView.sizeThatFits(.zero)
    }
}

// MARK: Text fields

/// How text fields look.
@MainActor @preconcurrency
public protocol TextFieldStyle {}

public struct DefaultTextFieldStyle: TextFieldStyle { public init() {} }
public struct PlainTextFieldStyle: TextFieldStyle { public init() {} }
public struct RoundedBorderTextFieldStyle: TextFieldStyle { public init() {} }

extension TextFieldStyle where Self == DefaultTextFieldStyle { public static var automatic: DefaultTextFieldStyle { .init() } }
extension TextFieldStyle where Self == PlainTextFieldStyle { public static var plain: PlainTextFieldStyle { .init() } }
extension TextFieldStyle where Self == RoundedBorderTextFieldStyle { public static var roundedBorder: RoundedBorderTextFieldStyle { .init() } }

enum _TextFieldBorderKey: EnvironmentKey { static var defaultValue: Bool { false } }
enum _KeyboardTypeKey: EnvironmentKey { static var defaultValue: UIKeyboardType { .default } }
enum _TextContentTypeKey: EnvironmentKey { static var defaultValue: UITextContentType? { nil } }
enum _AutocorrectionKey: EnvironmentKey { static var defaultValue: Bool? { nil } }
enum _AutocapitalizationKey: EnvironmentKey { static var defaultValue: TextInputAutocapitalization? { nil } }
enum _SubmitLabelKey: EnvironmentKey { static var defaultValue: SubmitLabel { .return } }
enum _OnSubmitKey: EnvironmentKey { static var defaultValue: [@MainActor () -> Void] { [] } }

/// How text input capitalizes.
public struct TextInputAutocapitalization: Sendable {
    let type: UITextAutocapitalizationType
    public static let never = TextInputAutocapitalization(type: .none)
    public static let words = TextInputAutocapitalization(type: .words)
    public static let sentences = TextInputAutocapitalization(type: .sentences)
    public static let characters = TextInputAutocapitalization(type: .allCharacters)
}

/// The return key's label.
public struct SubmitLabel: Sendable {
    let type: UIReturnKeyType
    public static let done = SubmitLabel(type: .done)
    public static let go = SubmitLabel(type: .go)
    public static let send = SubmitLabel(type: .send)
    public static let join = SubmitLabel(type: .join)
    public static let route = SubmitLabel(type: .route)
    public static let search = SubmitLabel(type: .search)
    public static let `return` = SubmitLabel(type: .default)
    public static let next = SubmitLabel(type: .next)
    public static let `continue` = SubmitLabel(type: .continue)
}

extension EnvironmentValues {
    var textFieldBordered: Bool {
        get { self[_TextFieldBorderKey.self] }
        set { self[_TextFieldBorderKey.self] = newValue }
    }
    var keyboardType: UIKeyboardType {
        get { self[_KeyboardTypeKey.self] }
        set { self[_KeyboardTypeKey.self] = newValue }
    }
    var textContentType: UITextContentType? {
        get { self[_TextContentTypeKey.self] }
        set { self[_TextContentTypeKey.self] = newValue }
    }
    /// Whether text fields turn autocorrection off; nil leaves the field's own setting.
    var _autocorrection: Bool? {
        get { self[_AutocorrectionKey.self] }
        set { self[_AutocorrectionKey.self] = newValue }
    }
    /// Whether text fields in the view turn autocorrection off.
    public var autocorrectionDisabled: Bool {
        get { _autocorrection ?? false }
        set { _autocorrection = newValue }
    }
    var autocapitalization: TextInputAutocapitalization? {
        get { self[_AutocapitalizationKey.self] }
        set { self[_AutocapitalizationKey.self] = newValue }
    }
    var submitLabel: SubmitLabel {
        get { self[_SubmitLabelKey.self] }
        set { self[_SubmitLabelKey.self] = newValue }
    }
    var onSubmit: [@MainActor () -> Void] {
        get { self[_OnSubmitKey.self] }
        set { self[_OnSubmitKey.self] = newValue }
    }
}

/// Where `onSubmit` actions come from.
public struct SubmitTriggers: OptionSet, Sendable {
    public let rawValue: Int
    public init(rawValue: Int) { self.rawValue = rawValue }
    public static let text = SubmitTriggers(rawValue: 1)
    public static let search = SubmitTriggers(rawValue: 2)
}

extension View {
    public func textFieldStyle<S: TextFieldStyle>(_ style: S) -> some View {
        environment(\.textFieldBordered, style is RoundedBorderTextFieldStyle)
    }
    public func keyboardType(_ type: UIKeyboardType) -> some View { environment(\.keyboardType, type) }
    public func textContentType(_ textContentType: UITextContentType?) -> some View { environment(\.textContentType, textContentType) }
    public func autocorrectionDisabled(_ disable: Bool = true) -> some View { environment(\.autocorrectionDisabled, disable) }
    public func disableAutocorrection(_ disable: Bool?) -> some View { environment(\._autocorrection, disable) }
    public func textInputAutocapitalization(_ autocapitalization: TextInputAutocapitalization?) -> some View {
        environment(\.autocapitalization, autocapitalization)
    }
    public func autocapitalization(_ style: UITextAutocapitalizationType) -> some View {
        environment(\.autocapitalization, TextInputAutocapitalization(type: style))
    }
    public func submitLabel(_ submitLabel: SubmitLabel) -> some View { environment(\.submitLabel, submitLabel) }
    /// Runs `action` when the user submits a text field inside (presses return).
    public func onSubmit(of triggers: SubmitTriggers = .text, _ action: @escaping @MainActor () -> Void) -> some View {
        transformEnvironment(\.onSubmit) { $0.append(action) }
    }
}

/// A one-line text field, bound to a string.
public struct TextField<Label: View>: View {
    let text: Binding<String>
    let prompt: String
    let isSecure: Bool
    let axis: Axis
    let label: Label
    let onEditingChanged: (Bool) -> Void
    let onCommit: () -> Void
    /// The binding from `TextField(_:text:selection:)`, if the field was made with one.
    var selection: Binding<TextSelection?>? = nil
    @Environment(\.self) private var environment

    public var body: some View {
        _TextFieldRepresentable(text: text, placeholder: prompt, isSecure: isSecure, environment: environment,
                                focus: environment.focusLink, onEditingChanged: onEditingChanged, onCommit: onCommit,
                                selection: selection)
    }
}

extension TextField where Label == Text {
    public init(_ titleKey: LocalizedStringKey, text: Binding<String>) {
        self.init(text: text, prompt: titleKey.resolve(table: nil, bundle: nil), isSecure: false, axis: .horizontal, label: Text(titleKey),
                  onEditingChanged: { _ in }, onCommit: {})
    }

    @_disfavoredOverload
    public init<S: StringProtocol>(_ title: S, text: Binding<String>) {
        self.init(text: text, prompt: String(title), isSecure: false, axis: .horizontal, label: Text(title), onEditingChanged: { _ in }, onCommit: {})
    }

    public init(_ titleKey: LocalizedStringKey, text: Binding<String>, prompt: Text?) {
        let placeholder = prompt?.plainString(in: EnvironmentValues()) ?? titleKey.resolve(table: nil, bundle: nil)
        self.init(text: text, prompt: placeholder, isSecure: false, axis: .horizontal, label: Text(titleKey), onEditingChanged: { _ in }, onCommit: {})
    }

    /// A field that grows along `axis`. AndroidKit's fields are one line.
    public init(_ titleKey: LocalizedStringKey, text: Binding<String>, axis: Axis) {
        self.init(text: text, prompt: titleKey.resolve(table: nil, bundle: nil), isSecure: false, axis: axis, label: Text(titleKey),
                  onEditingChanged: { _ in }, onCommit: {})
    }

    @_disfavoredOverload
    public init<S: StringProtocol>(_ title: S, text: Binding<String>, axis: Axis) {
        self.init(text: text, prompt: String(title), isSecure: false, axis: axis, label: Text(title), onEditingChanged: { _ in }, onCommit: {})
    }

    public init(_ titleKey: LocalizedStringKey, text: Binding<String>, onEditingChanged: @escaping (Bool) -> Void, onCommit: @escaping () -> Void) {
        self.init(text: text, prompt: titleKey.resolve(table: nil, bundle: nil), isSecure: false, axis: .horizontal, label: Text(titleKey),
                  onEditingChanged: onEditingChanged, onCommit: onCommit)
    }

    @_disfavoredOverload
    public init<S: StringProtocol>(_ title: S, text: Binding<String>, onEditingChanged: @escaping (Bool) -> Void,
                                   onCommit: @escaping () -> Void) {
        self.init(text: text, prompt: String(title), isSecure: false, axis: .horizontal, label: Text(title),
                  onEditingChanged: onEditingChanged, onCommit: onCommit)
    }

    /// A field for a value converted with a format style.
    public init<F: ParseableFormatStyle>(_ titleKey: LocalizedStringKey, value: Binding<F.FormatInput>, format: F, prompt: Text? = nil)
    where F.FormatOutput == String {
        let binding = Binding<String>(get: { format.format(value.wrappedValue) }, set: { if let parsed = try? format.parseStrategy.parse($0) { value.wrappedValue = parsed } })
        self.init(titleKey, text: binding)
    }
}

extension TextField {
    public init(text: Binding<String>, prompt: Text? = nil, @ViewBuilder label: () -> Label) {
        self.init(text: text, prompt: prompt?.plainString(in: EnvironmentValues()) ?? "", isSecure: false, axis: .horizontal, label: label(),
                  onEditingChanged: { _ in }, onCommit: {})
    }

    /// A field that grows along `axis`, labelled by `label`. AndroidKit's fields are one line.
    public init(text: Binding<String>, prompt: Text? = nil, axis: Axis, @ViewBuilder label: () -> Label) {
        self.init(text: text, prompt: prompt?.plainString(in: EnvironmentValues()) ?? "", isSecure: false, axis: axis, label: label(),
                  onEditingChanged: { _ in }, onCommit: {})
    }
}

/// A text field whose text is hidden.
public struct SecureField<Label: View>: View {
    let text: Binding<String>
    let prompt: String
    let label: Label
    var onCommit: () -> Void = {}
    @Environment(\.self) private var environment

    public var body: some View {
        _TextFieldRepresentable(text: text, placeholder: prompt, isSecure: true, environment: environment, focus: environment.focusLink,
                                onEditingChanged: { _ in }, onCommit: onCommit)
    }
}

extension SecureField where Label == Text {
    public init(_ titleKey: LocalizedStringKey, text: Binding<String>) {
        self.init(text: text, prompt: titleKey.resolve(table: nil, bundle: nil), label: Text(titleKey))
    }

    @_disfavoredOverload
    public init<S: StringProtocol>(_ title: S, text: Binding<String>) { self.init(text: text, prompt: String(title), label: Text(title)) }
}

/// A UITextField bound to a string.
struct _TextFieldRepresentable: UIViewRepresentable {
    let text: Binding<String>
    let placeholder: String
    let isSecure: Bool
    let environment: EnvironmentValues
    let focus: FocusLink?
    let onEditingChanged: (Bool) -> Void
    let onCommit: () -> Void
    var selection: Binding<TextSelection?>? = nil

    final class Coordinator: NSObject, UITextFieldDelegate {
        var parent: _TextFieldRepresentable
        init(_ parent: _TextFieldRepresentable) { self.parent = parent }

        func textFieldDidChangeSelection(_ textField: UITextField) {
            guard let binding = parent.selection, let range = textField.selectedTextRange else { return }
            let start = textField.offset(from: textField.beginningOfDocument, to: range.start)
            let end = textField.offset(from: textField.beginningOfDocument, to: range.end)
            let selection = TextSelection(_utf16Range: NSRange(location: start, length: end - start), in: textField.text ?? "")
            if binding.wrappedValue != selection { binding.wrappedValue = selection }
        }

        func textFieldDidBeginEditing(_ textField: UITextField) {
            parent.onEditingChanged(true)
            parent.focus?.set(true)
        }

        func textFieldDidEndEditing(_ textField: UITextField) {
            parent.onEditingChanged(false)
            parent.focus?.set(false)
        }

        func textFieldShouldReturn(_ textField: UITextField) -> Bool {
            parent.onCommit()
            for action in parent.environment.onSubmit { action() }
            textField.resignFirstResponder()
            return true
        }
    }

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> UITextField {
        let field = UITextField()
        field.delegate = context.coordinator
        let coordinator = context.coordinator
        field.addAction(UIAction { [weak field] _ in
            guard let field else { return }
            let value = field.text ?? ""
            if coordinator.parent.text.wrappedValue != value { coordinator.parent.text.wrappedValue = value }
        }, for: .editingChanged)
        return field
    }

    func updateUIView(_ field: UITextField, context: Context) {
        context.coordinator.parent = self
        let value = text.wrappedValue
        if field.text != value { field.text = value }
        if field.placeholder != placeholder { field.placeholder = placeholder }
        if let wanted = selection?.wrappedValue?._utf16Range(in: value), let current = field.selectedTextRange,
           field.offset(from: field.beginningOfDocument, to: current.start) != wanted.location
            || field.offset(from: current.start, to: current.end) != wanted.length,
           let start = field.position(from: field.beginningOfDocument, offset: wanted.location),
           let end = field.position(from: start, offset: wanted.length) {
            field.selectedTextRange = field.textRange(from: start, to: end)
        }
        field.isSecureTextEntry = isSecure
        let env = context.environment
        field.font = (env.font ?? .body).uiFont(compatibleWith: env.traitCollection)
        field.textColor = env.foregroundColor
        field.textAlignment = env.multilineTextAlignment == .center ? .center : env.multilineTextAlignment == .trailing ? .right : .natural
        field.keyboardType = env.keyboardType
        field.textContentType = env.textContentType
        if let disabled = env._autocorrection { field.autocorrectionType = disabled ? .no : .yes }
        if let capitalization = env.autocapitalization { field.autocapitalizationType = capitalization.type }
        field.returnKeyType = env.submitLabel.type
        field.borderStyle = env.textFieldBordered ? .roundedRect : .none
        field.isEnabled = env.isEnabled
        if let focus {
            if focus.isFocused && !field.isFirstResponder { DispatchQueue.main.async { field.becomeFirstResponder() } }
            if !focus.isFocused && field.isFirstResponder { DispatchQueue.main.async { field.resignFirstResponder() } }
        }
    }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView: UITextField, context: Context) -> CGSize? {
        let fitted = uiView.sizeThatFits(CGSize(width: proposal.width ?? 0, height: 0))
        return CGSize(width: proposal.width.map { $0.isFinite ? $0 : fitted.width } ?? max(fitted.width, 100), height: max(fitted.height, 22))
    }
}

// MARK: Progress

/// A spinner, or a bar for known progress.
public struct ProgressView<Label: View, CurrentValueLabel: View>: View {
    let fraction: Double?
    let label: Label?
    var currentValueLabel: CurrentValueLabel? = nil
    /// For a timer's progress: the interval and whether the bar empties.
    var timer: (interval: ClosedRange<Date>, countsDown: Bool)? = nil
    var usesDefaultStyle = false

    public var body: some View {
        if let timer {
            TimelineView(.periodic(from: timer.interval.lowerBound, by: 1)) { context in
                styled(fraction: _timerFraction(timer.interval, countsDown: timer.countsDown, at: context.date))
            }
        } else {
            styled(fraction: fraction)
        }
    }

    private func styled(fraction: Double?) -> some View {
        let configuration = ProgressViewStyleConfiguration(
            fractionCompleted: fraction, label: label.map { .init(view: $0) },
            currentValueLabel: currentValueLabel.map { .init(view: $0) })
        return Group {
            if usesDefaultStyle {
                DefaultProgressViewStyle().makeBody(configuration: configuration)
            } else {
                _StyledBody(configuration: configuration) { DefaultProgressViewStyle().makeBody(configuration: $0) }
            }
        }
    }
}

/// How far through `interval` `date` is, from 0 to 1, or from 1 to 0 when counting down.
func _timerFraction(_ interval: ClosedRange<Date>, countsDown: Bool, at date: Date) -> Double {
    let length = interval.upperBound.timeIntervalSince(interval.lowerBound)
    let done = length > 0 ? min(1, max(0, date.timeIntervalSince(interval.lowerBound) / length)) : 1
    return countsDown ? 1 - done : done
}

extension ProgressView where Label == EmptyView, CurrentValueLabel == EmptyView {
    /// A spinner.
    public init() {
        fraction = nil
        label = nil
    }

    /// A bar at `value` out of `total`, or a spinner when `value` is nil.
    public init<V: BinaryFloatingPoint>(value: V?, total: V = 1.0) {
        fraction = value.map { total > 0 ? Double($0 / total) : 0 }
        label = nil
    }

    /// A bar for a `Progress`, as it is when the view is made.
    public init(_ progress: Progress) {
        fraction = progress.isIndeterminate ? nil : progress.fractionCompleted
        label = nil
    }
}

extension ProgressView where CurrentValueLabel == EmptyView {
    public init(@ViewBuilder label: () -> Label) {
        fraction = nil
        self.label = label()
    }

    public init<V: BinaryFloatingPoint>(value: V?, total: V = 1.0, @ViewBuilder label: () -> Label) {
        fraction = value.map { total > 0 ? Double($0 / total) : 0 }
        self.label = label()
    }
}

extension ProgressView {
    /// A bar at `value` out of `total`, with a label above it and the current value under it.
    public init<V: BinaryFloatingPoint>(value: V?, total: V = 1.0, @ViewBuilder label: () -> Label,
                                        @ViewBuilder currentValueLabel: () -> CurrentValueLabel) {
        fraction = value.map { total > 0 ? Double($0 / total) : 0 }
        self.label = label()
        self.currentValueLabel = currentValueLabel()
    }

    /// A bar that fills, or empties when `countsDown`, over `timerInterval`, with a label and a current value label.
    public init(timerInterval: ClosedRange<Date>, countsDown: Bool = true, @ViewBuilder label: () -> Label,
                @ViewBuilder currentValueLabel: () -> CurrentValueLabel) {
        fraction = nil
        self.label = label()
        self.currentValueLabel = currentValueLabel()
        timer = (timerInterval, countsDown)
    }
}

extension ProgressView where CurrentValueLabel == DefaultDateProgressLabel {
    /// A bar that fills, or empties when `countsDown`, over `timerInterval`, with the time left under it.
    public init(timerInterval: ClosedRange<Date>, countsDown: Bool = true, @ViewBuilder label: () -> Label) {
        fraction = nil
        self.label = label()
        currentValueLabel = DefaultDateProgressLabel(interval: timerInterval, countsDown: countsDown)
        timer = (timerInterval, countsDown)
    }
}

extension ProgressView where Label == EmptyView, CurrentValueLabel == DefaultDateProgressLabel {
    /// A bar that fills, or empties when `countsDown`, over `timerInterval`, with the time left under it.
    public init(timerInterval: ClosedRange<Date>, countsDown: Bool = true) {
        fraction = nil
        label = nil
        currentValueLabel = DefaultDateProgressLabel(interval: timerInterval, countsDown: countsDown)
        timer = (timerInterval, countsDown)
    }
}

extension ProgressView where Label == ProgressViewStyleConfiguration.Label, CurrentValueLabel == ProgressViewStyleConfiguration.CurrentValueLabel {
    /// A progress view from a style's configuration, with the default look.
    public init(_ configuration: ProgressViewStyleConfiguration) {
        fraction = configuration.fractionCompleted
        label = configuration.label
        currentValueLabel = configuration.currentValueLabel
        usesDefaultStyle = true
    }
}

extension ProgressView where Label == Text, CurrentValueLabel == EmptyView {
    public init(_ titleKey: LocalizedStringKey) {
        fraction = nil
        label = Text(titleKey)
    }

    @_disfavoredOverload
    public init(_ titleResource: LocalizedStringResource) {
        fraction = nil
        label = Text(titleResource)
    }

    @_disfavoredOverload
    public init<S: StringProtocol>(_ title: S) {
        fraction = nil
        label = Text(title)
    }

    public init<V: BinaryFloatingPoint>(_ titleKey: LocalizedStringKey, value: V?, total: V = 1.0) {
        fraction = value.map { total > 0 ? Double($0 / total) : 0 }
        label = Text(titleKey)
    }
}

/// The time left in a timer progress view's interval, as minutes and seconds.
public struct DefaultDateProgressLabel: View {
    let interval: ClosedRange<Date>
    let countsDown: Bool

    public var body: some View {
        TimelineView(.periodic(from: interval.lowerBound, by: 1)) { context in
            let left = max(0, interval.upperBound.timeIntervalSince(max(context.date, interval.lowerBound)))
            let shown = countsDown ? left : interval.upperBound.timeIntervalSince(interval.lowerBound) - left
            Text(_timerText(shown, showsHours: false)).monospacedDigit()
        }
    }
}

/// `seconds` as a timer shows it: minutes and seconds, with hours first when there are any or `showsHours`.
func _timerText(_ seconds: TimeInterval, showsHours: Bool) -> String {
    let total = Int(max(0, seconds).rounded(.down))
    let h = total / 3600, m = (total % 3600) / 60, s = total % 60
    func two(_ n: Int) -> String { n < 10 ? "0\(n)" : "\(n)" }
    if h > 0 || showsHours { return "\(h):\(two(m)):\(two(s))" }
    return "\(m):\(two(s))"
}

/// How progress views look.
@MainActor @preconcurrency
public protocol ProgressViewStyle {
    associatedtype Body: View
    typealias Configuration = ProgressViewStyleConfiguration
    @ViewBuilder @MainActor @preconcurrency func makeBody(configuration: Self.Configuration) -> Self.Body
}

/// What a progress view style gets: how much is done, if known, and the labels.
public struct ProgressViewStyleConfiguration {
    @MainActor @preconcurrency public struct Label: _ConfigurationPart {
        let view: any View
        public typealias Body = Never
    }

    @MainActor @preconcurrency public struct CurrentValueLabel: _ConfigurationPart {
        let view: any View
        public typealias Body = Never
    }

    public let fractionCompleted: Double?
    public var label: ProgressViewStyleConfiguration.Label?
    public var currentValueLabel: ProgressViewStyleConfiguration.CurrentValueLabel?
}

/// A spinner, whatever the progress, with the label under it.
public struct CircularProgressViewStyle: ProgressViewStyle {
    let tint: Color?
    public init() { tint = nil }
    @available(*, deprecated)
    public init(tint: Color) { self.tint = tint }

    public func makeBody(configuration: CircularProgressViewStyle.Configuration) -> some View {
        VStack(spacing: 8) {
            _Spinner()
            if let label = configuration.label { label.foregroundStyle(.secondary) }
            if let current = configuration.currentValueLabel { current.font(.caption).foregroundStyle(.secondary) }
        }
        .tint(tint)
    }
}

/// A bar, with the label above it and the current value under it; a spinner while the progress isn't known.
public struct LinearProgressViewStyle: ProgressViewStyle {
    let tint: Color?
    public init() { tint = nil }
    @available(*, deprecated)
    public init(tint: Color) { self.tint = tint }

    public func makeBody(configuration: LinearProgressViewStyle.Configuration) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            if let label = configuration.label { label }
            if let fraction = configuration.fractionCompleted { _ProgressBar(fraction: fraction) } else { _ProgressBar(fraction: 0) }
            if let current = configuration.currentValueLabel { current.font(.caption).foregroundStyle(.secondary) }
        }
        .tint(tint)
    }
}

/// A bar for known progress and a spinner otherwise.
public struct DefaultProgressViewStyle: ProgressViewStyle {
    public init() {}

    public func makeBody(configuration: DefaultProgressViewStyle.Configuration) -> some View {
        Group {
            if configuration.fractionCompleted != nil {
                LinearProgressViewStyle().makeBody(configuration: configuration)
            } else {
                CircularProgressViewStyle().makeBody(configuration: configuration)
            }
        }
    }
}

extension ProgressViewStyle where Self == CircularProgressViewStyle { public static var circular: CircularProgressViewStyle { .init() } }
extension ProgressViewStyle where Self == LinearProgressViewStyle { public static var linear: LinearProgressViewStyle { .init() } }
extension ProgressViewStyle where Self == DefaultProgressViewStyle { public static var automatic: DefaultProgressViewStyle { .init() } }

extension View {
    /// The style of progress views inside.
    public func progressViewStyle<S: ProgressViewStyle>(_ style: S) -> some View {
        _controlStyle(_AnyControlStyle<ProgressViewStyleConfiguration> { style.makeBody(configuration: $0) })
    }
}

struct _Spinner: UIViewRepresentable {
    func makeUIView(context: Context) -> UIActivityIndicatorView {
        let view = UIActivityIndicatorView(style: .medium)
        view.startAnimating()
        return view
    }

    func updateUIView(_ view: UIActivityIndicatorView, context: Context) {
        if let tint = context.environment.tint { view.color = tint._resolve(in: context.environment).color }
    }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView: UIActivityIndicatorView, context: Context) -> CGSize? {
        uiView.intrinsicContentSize.width > 0 ? uiView.intrinsicContentSize : CGSize(width: 20, height: 20)
    }
}

struct _ProgressBar: UIViewRepresentable {
    let fraction: Double

    func makeUIView(context: Context) -> UIProgressView { UIProgressView(progressViewStyle: .default) }

    func updateUIView(_ view: UIProgressView, context: Context) {
        view.progress = Float(max(0, min(1, fraction)))
        if let tint = context.environment.tint { view.progressTintColor = tint._resolve(in: context.environment).color }
    }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView: UIProgressView, context: Context) -> CGSize? {
        CGSize(width: proposal.width.map { $0.isFinite ? $0 : 100 } ?? 100, height: 4)
    }
}

// MARK: Divider and Link

/// A thin line between views: across a vertical stack, or up and down in a horizontal one.
public struct Divider: View, _PrimitiveView {
    public init() {}
    public typealias Body = Never
    func _makeNode() -> ViewNode { DividerNode() }
}

@MainActor final class DividerNode: ViewNode {
    let line = _ShapeHostView()

    override func update(_ view: any View) {
        line.backgroundColor = UIColor.separator.resolvedColor(with: environment.traitCollection)
    }

    /// Which way the stack around it runs: dividers in a row are vertical.
    private var inRow: Bool {
        var node = parent
        while let current = node {
            if let stack = current as? StackNode { return stack.zAlignment == nil && stack.algorithm.axis == .horizontal }
            if current is ListNode || current is TransparentNode || current is ModifierNode<_EnvironmentModifier> {
                node = current.parent
                continue
            }
            return false
        }
        return false
    }

    override func measure(_ proposal: ProposedViewSize) -> CGSize {
        let thickness = 1 / max(environment.displayScale, 1)
        if inRow { return CGSize(width: thickness, height: proposal.height.map { $0.isFinite ? $0 : 10 } ?? 10) }
        return CGSize(width: proposal.width.map { $0.isFinite ? $0 : 10 } ?? 10, height: thickness)
    }

    override func placeContent(in rect: CGRect, proposal: ProposedViewSize, container: UIView) {
        attach(line, to: container, rect: rect)
    }

    override func removeViews() { line.removeFromSuperview() }
}

/// A button that opens a URL through the environment's `openURL`.
public struct Link<Label: View>: View {
    let destination: URL
    let label: Label
    @Environment(\.openURL) private var openURL

    public init(destination: URL, @ViewBuilder label: () -> Label) {
        self.destination = destination
        self.label = label()
    }

    public var body: some View {
        Button { openURL(destination) } label: { label }
    }
}

extension Link where Label == Text {
    public init(_ titleKey: LocalizedStringKey, destination: URL) { self.init(destination: destination) { Text(titleKey) } }

    @_disfavoredOverload
    public init<S: StringProtocol>(_ title: S, destination: URL) { self.init(destination: destination) { Text(title) } }
}
