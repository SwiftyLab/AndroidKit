// Group boxes, labeled content, control groups and the styles of forms, disclosure groups and text editors.
import UIKit

// MARK: GroupBox

/// A box with a rounded background around content, with an optional label above it.
public struct GroupBox<Label: View, Content: View>: View {
    let label: Label
    let content: Content
    let usesDefaultStyle: Bool

    public init(@ViewBuilder content: () -> Content, @ViewBuilder label: () -> Label) {
        self.label = label()
        self.content = content()
        usesDefaultStyle = false
    }

    @available(*, deprecated, renamed: "GroupBox(content:label:)")
    public init(label: Label, @ViewBuilder content: () -> Content) {
        self.label = label
        self.content = content()
        usesDefaultStyle = false
    }

    public var body: some View {
        let configuration = GroupBoxStyleConfiguration(label: .init(view: label), content: .init(view: content))
        if usesDefaultStyle {
            DefaultGroupBoxStyle().makeBody(configuration: configuration)
        } else {
            _StyledBody(configuration: configuration) { DefaultGroupBoxStyle().makeBody(configuration: $0) }
        }
    }
}

extension GroupBox where Label == GroupBoxStyleConfiguration.Label, Content == GroupBoxStyleConfiguration.Content {
    /// A group box from a style's configuration, with the default look.
    public init(_ configuration: GroupBoxStyleConfiguration) {
        label = configuration.label
        content = configuration.content
        usesDefaultStyle = true
    }
}

extension GroupBox where Label == EmptyView {
    public init(@ViewBuilder content: () -> Content) { self.init(content: content) { EmptyView() } }
}

extension GroupBox where Label == Text {
    public init(_ titleKey: LocalizedStringKey, @ViewBuilder content: () -> Content) { self.init(content: content) { Text(titleKey) } }

    @_disfavoredOverload
    public init(_ titleResource: LocalizedStringResource, @ViewBuilder content: () -> Content) {
        self.init(content: content) { Text(titleResource) }
    }

    @_disfavoredOverload
    public init<S: StringProtocol>(_ title: S, @ViewBuilder content: () -> Content) { self.init(content: content) { Text(title) } }
}

/// How group boxes look.
@MainActor @preconcurrency
public protocol GroupBoxStyle {
    associatedtype Body: View
    typealias Configuration = GroupBoxStyleConfiguration
    @ViewBuilder @MainActor @preconcurrency func makeBody(configuration: Self.Configuration) -> Self.Body
}

/// What a group box style gets: the label and the content.
public struct GroupBoxStyleConfiguration {
    @MainActor @preconcurrency public struct Label: _ConfigurationPart {
        let view: any View
        public typealias Body = Never
    }

    @MainActor @preconcurrency public struct Content: _ConfigurationPart {
        let view: any View
        public typealias Body = Never
    }

    public let label: GroupBoxStyleConfiguration.Label
    public let content: GroupBoxStyleConfiguration.Content
}

/// The label in a headline font over the content, in a rounded box of the secondary grouped background.
public struct DefaultGroupBoxStyle: GroupBoxStyle {
    public init() {}

    public func makeBody(configuration: DefaultGroupBoxStyle.Configuration) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            configuration.label.font(.headline)
            configuration.content
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(Color(uiColor: .secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 10))
    }
}

extension GroupBoxStyle where Self == DefaultGroupBoxStyle {
    public static var automatic: DefaultGroupBoxStyle { .init() }
}

extension View {
    /// Sets the style of group boxes inside; `groupBoxStyle(_:)` calls it.
    func _groupBoxStyle<S: GroupBoxStyle>(_ style: S) -> some View {
        _controlStyle(_AnyControlStyle<GroupBoxStyleConfiguration> { style.makeBody(configuration: $0) })
    }
}

// MARK: LabeledContent

/// A value with a label: the label at the leading edge and the value, in the secondary color, at the trailing one.
public struct LabeledContent<Label, Content> {
    let label: Label
    let content: Content
    var usesDefaultStyle = false
}

extension LabeledContent: View where Label: View, Content: View {
    public init(@ViewBuilder content: () -> Content, @ViewBuilder label: () -> Label) {
        self.label = label()
        self.content = content()
    }

    public var body: some View {
        let configuration = LabeledContentStyleConfiguration(label: .init(view: label), content: .init(view: content))
        if usesDefaultStyle {
            AutomaticLabeledContentStyle().makeBody(configuration: configuration)
        } else {
            _StyledBody(configuration: configuration) { AutomaticLabeledContentStyle().makeBody(configuration: $0) }
        }
    }
}

extension LabeledContent where Label == Text, Content: View {
    public init(_ titleKey: LocalizedStringKey, @ViewBuilder content: () -> Content) {
        self.init(label: Text(titleKey), content: content())
    }

    @_disfavoredOverload
    public init<S: StringProtocol>(_ title: S, @ViewBuilder content: () -> Content) {
        self.init(label: Text(title), content: content())
    }

    @_disfavoredOverload
    public init(_ titleResource: LocalizedStringResource, @ViewBuilder content: () -> Content) {
        self.init(label: Text(titleResource), content: content())
    }
}

extension LabeledContent where Label == Text, Content == Text {
    public init<S: StringProtocol>(_ titleKey: LocalizedStringKey, value: S) {
        self.init(label: Text(titleKey), content: Text(value))
    }

    @_disfavoredOverload
    public init<S1: StringProtocol, S2: StringProtocol>(_ title: S1, value: S2) {
        self.init(label: Text(title), content: Text(value))
    }

    @_disfavoredOverload
    public init<S: StringProtocol>(_ titleResource: LocalizedStringResource, value: S) {
        self.init(label: Text(titleResource), content: Text(value))
    }

    public init<F: FormatStyle>(_ titleKey: LocalizedStringKey, value: F.FormatInput, format: F)
    where F.FormatInput: Equatable, F.FormatOutput == String {
        self.init(label: Text(titleKey), content: Text(format.format(value)))
    }

    @_disfavoredOverload
    public init<S: StringProtocol, F: FormatStyle>(_ title: S, value: F.FormatInput, format: F)
    where F.FormatInput: Equatable, F.FormatOutput == String {
        self.init(label: Text(title), content: Text(format.format(value)))
    }

    @_disfavoredOverload
    public init<F: FormatStyle>(_ titleResource: LocalizedStringResource, value: F.FormatInput, format: F)
    where F.FormatInput: Equatable, F.FormatOutput == String {
        self.init(label: Text(titleResource), content: Text(format.format(value)))
    }
}

extension LabeledContent where Label == LabeledContentStyleConfiguration.Label, Content == LabeledContentStyleConfiguration.Content {
    /// Labeled content from a style's configuration, with the default look.
    public init(_ configuration: LabeledContentStyleConfiguration) {
        self.init(label: configuration.label, content: configuration.content, usesDefaultStyle: true)
    }
}

/// How labeled content looks.
@MainActor @preconcurrency
public protocol LabeledContentStyle {
    associatedtype Body: View
    typealias Configuration = LabeledContentStyleConfiguration
    @ViewBuilder @MainActor @preconcurrency func makeBody(configuration: Self.Configuration) -> Self.Body
}

/// What a labeled content style gets.
public struct LabeledContentStyleConfiguration {
    @MainActor @preconcurrency public struct Label: _ConfigurationPart {
        let view: any View
        public typealias Body = Never
    }

    @MainActor @preconcurrency public struct Content: _ConfigurationPart {
        let view: any View
        public typealias Body = Never
    }

    public let label: LabeledContentStyleConfiguration.Label
    public let content: LabeledContentStyleConfiguration.Content
}

/// The label, then the content at the trailing edge in the secondary color.
public struct AutomaticLabeledContentStyle: LabeledContentStyle {
    public init() {}

    public func makeBody(configuration: AutomaticLabeledContentStyle.Configuration) -> some View {
        HStack(alignment: .firstTextBaseline) {
            configuration.label
            Spacer(minLength: 8)
            configuration.content.foregroundStyle(.secondary).multilineTextAlignment(.trailing)
        }
    }
}

extension LabeledContentStyle where Self == AutomaticLabeledContentStyle {
    public static var automatic: AutomaticLabeledContentStyle { .init() }
}

extension View {
    /// Sets the style of labeled content inside; `labeledContentStyle(_:)` calls it.
    func _labeledContentStyle<S: LabeledContentStyle>(_ style: S) -> some View {
        _controlStyle(_AnyControlStyle<LabeledContentStyleConfiguration> { style.makeBody(configuration: $0) })
    }
}

// MARK: ControlGroup

/// Controls that belong together, shown side by side.
public struct ControlGroup<Content: View>: View {
    let content: Content
    let label: (any View)?
    var usesDefaultStyle = false

    public init(@ViewBuilder content: () -> Content) {
        self.content = content()
        label = (self.content as? any _LabeledControlGroupContentProtocol)?.anyLabel
    }

    public var body: some View {
        let inner: any View = (content as? any _LabeledControlGroupContentProtocol)?.anyContent ?? content
        let configuration = ControlGroupStyleConfiguration(content: .init(view: inner), label: .init(view: label ?? EmptyView()))
        if usesDefaultStyle {
            AutomaticControlGroupStyle().makeBody(configuration: configuration)
        } else {
            _StyledBody(configuration: configuration) { AutomaticControlGroupStyle().makeBody(configuration: $0) }
        }
    }
}

extension ControlGroup where Content == ControlGroupStyleConfiguration.Content {
    /// A control group from a style's configuration, with the default look.
    public init(_ configuration: ControlGroupStyleConfiguration) {
        content = configuration.content
        label = configuration.label
        usesDefaultStyle = true
    }
}

extension ControlGroup {
    public init<C: View, L: View>(@ViewBuilder content: () -> C, @ViewBuilder label: () -> L) where Content == LabeledControlGroupContent<C, L> {
        self.init { LabeledControlGroupContent(content: content(), label: label()) }
    }

    public init<C: View>(_ titleKey: LocalizedStringKey, @ViewBuilder content: () -> C) where Content == LabeledControlGroupContent<C, Text> {
        self.init(content: content) { Text(titleKey) }
    }

    @_disfavoredOverload
    public init<C: View>(_ titleResource: LocalizedStringResource, @ViewBuilder content: () -> C) where Content == LabeledControlGroupContent<C, Text> {
        self.init(content: content) { Text(titleResource) }
    }

    @_disfavoredOverload
    public init<C: View, S: StringProtocol>(_ title: S, @ViewBuilder content: () -> C) where Content == LabeledControlGroupContent<C, Text> {
        self.init(content: content) { Text(title) }
    }

    public init<C: View>(_ titleKey: LocalizedStringKey, systemImage: String, @ViewBuilder content: () -> C)
    where Content == LabeledControlGroupContent<C, SwiftUI.Label<Text, Image>> {
        self.init(content: content) { SwiftUI.Label(titleKey, systemImage: systemImage) }
    }

    @_disfavoredOverload
    public init<C: View>(_ titleResource: LocalizedStringResource, systemImage: String, @ViewBuilder content: () -> C)
    where Content == LabeledControlGroupContent<C, SwiftUI.Label<Text, Image>> {
        self.init(content: content) { SwiftUI.Label(title: { Text(titleResource) }, icon: { Image(systemName: systemImage) }) }
    }

    @_disfavoredOverload
    public init<C: View, S: StringProtocol>(_ title: S, systemImage: String, @ViewBuilder content: () -> C)
    where Content == LabeledControlGroupContent<C, SwiftUI.Label<Text, Image>> {
        self.init(content: content) { SwiftUI.Label(title, systemImage: systemImage) }
    }

    public init<C: View>(_ titleKey: LocalizedStringKey, image: ImageResource, @ViewBuilder content: () -> C)
    where Content == LabeledControlGroupContent<C, SwiftUI.Label<Text, Image>> {
        self.init(content: content) { SwiftUI.Label(title: { Text(titleKey) }, icon: { Image(image) }) }
    }

    @_disfavoredOverload
    public init<C: View>(_ titleResource: LocalizedStringResource, image: ImageResource, @ViewBuilder content: () -> C)
    where Content == LabeledControlGroupContent<C, SwiftUI.Label<Text, Image>> {
        self.init(content: content) { SwiftUI.Label(title: { Text(titleResource) }, icon: { Image(image) }) }
    }

    @_disfavoredOverload
    public init<C: View, S: StringProtocol>(_ title: S, image: ImageResource, @ViewBuilder content: () -> C)
    where Content == LabeledControlGroupContent<C, SwiftUI.Label<Text, Image>> {
        self.init(content: content) { SwiftUI.Label(title: { Text(title) }, icon: { Image(image) }) }
    }
}

/// A control group's content with its label, which menu styles show.
public struct LabeledControlGroupContent<Content: View, Label: View>: View {
    let content: Content
    let label: Label

    public var body: some View { content }
}

protocol _LabeledControlGroupContentProtocol {
    var anyContent: any View { get }
    var anyLabel: any View { get }
}

extension LabeledControlGroupContent: _LabeledControlGroupContentProtocol {
    var anyContent: any View { content }
    var anyLabel: any View { label }
}

/// How control groups look.
@MainActor @preconcurrency
public protocol ControlGroupStyle {
    associatedtype Body: View
    typealias Configuration = ControlGroupStyleConfiguration
    @ViewBuilder @MainActor @preconcurrency func makeBody(configuration: Self.Configuration) -> Self.Body
}

/// What a control group style gets.
public struct ControlGroupStyleConfiguration {
    @MainActor @preconcurrency public struct Content: _ConfigurationPart {
        let view: any View
        public typealias Body = Never
    }

    @MainActor @preconcurrency public struct Label: _ConfigurationPart {
        let view: any View
        public typealias Body = Never
    }

    public let content: ControlGroupStyleConfiguration.Content
    public let label: ControlGroupStyleConfiguration.Label
}

/// The controls side by side, each a bordered button that takes an equal share of the width.
public struct AutomaticControlGroupStyle: ControlGroupStyle {
    public func makeBody(configuration: AutomaticControlGroupStyle.Configuration) -> some View {
        HStack(spacing: 8) { configuration.content }
            .buttonStyle(.bordered)
            .labelStyle(.iconOnly)
    }
}

/// The controls side by side as a palette of icons.
public struct PaletteControlGroupStyle: ControlGroupStyle {
    public init() {}

    public func makeBody(configuration: PaletteControlGroupStyle.Configuration) -> some View {
        HStack(spacing: 4) { configuration.content }
            .buttonStyle(.borderless)
            .labelStyle(.iconOnly)
    }
}

extension ControlGroupStyle where Self == AutomaticControlGroupStyle {
    public static var automatic: AutomaticControlGroupStyle { AutomaticControlGroupStyle() }
}

extension ControlGroupStyle where Self == PaletteControlGroupStyle {
    public static var palette: PaletteControlGroupStyle { .init() }
}

/// The controls in a menu, opened from a button that shows the group's label.
nonisolated public struct MenuControlGroupStyle: ControlGroupStyle {
    nonisolated public init() {}

    public func makeBody(configuration: MenuControlGroupStyle.Configuration) -> some View {
        Menu { configuration.content } label: { configuration.label }
    }
}

/// The controls in a menu, as `MenuControlGroupStyle` shows them. Differs from iOS: the menu lists the controls
/// one per row, as Android's menus can't put them side by side.
nonisolated public struct CompactMenuControlGroupStyle: ControlGroupStyle {
    nonisolated public init() {}

    public func makeBody(configuration: CompactMenuControlGroupStyle.Configuration) -> some View {
        Menu { configuration.content } label: { configuration.label }
    }
}

/// The controls side by side as borderless icons, as navigation bars show back and forward buttons.
nonisolated public struct NavigationControlGroupStyle: ControlGroupStyle {
    nonisolated public init() {}

    public func makeBody(configuration: NavigationControlGroupStyle.Configuration) -> some View {
        HStack(spacing: 0) { configuration.content }
            .buttonStyle(.borderless)
            .labelStyle(.iconOnly)
    }
}

extension ControlGroupStyle where Self == MenuControlGroupStyle {
    nonisolated public static var menu: MenuControlGroupStyle { .init() }
}

extension ControlGroupStyle where Self == CompactMenuControlGroupStyle {
    nonisolated public static var compactMenu: CompactMenuControlGroupStyle { .init() }
}

extension ControlGroupStyle where Self == NavigationControlGroupStyle {
    @MainActor @preconcurrency public static var navigation: NavigationControlGroupStyle { .init() }
}

extension View {
    /// Sets the style of control groups inside; `controlGroupStyle(_:)` calls it.
    func _controlGroupStyle<S: ControlGroupStyle>(_ style: S) -> some View {
        _controlStyle(_AnyControlStyle<ControlGroupStyleConfiguration> { style.makeBody(configuration: $0) })
    }
}

// MARK: Form styles

/// How forms look.
@MainActor @preconcurrency
public protocol FormStyle {
    associatedtype Body: View
    typealias Configuration = FormStyleConfiguration
    @ViewBuilder @MainActor @preconcurrency func makeBody(configuration: Self.Configuration) -> Self.Body
}

/// What a form style gets: the form's content.
public struct FormStyleConfiguration {
    @MainActor @preconcurrency public struct Content: _ConfigurationPart {
        let view: any View
        public typealias Body = Never
    }

    public let content: FormStyleConfiguration.Content
}

/// Rows in sections with rounded backgrounds, in a scrolling list.
public struct GroupedFormStyle: FormStyle {
    public init() {}

    public func makeBody(configuration: GroupedFormStyle.Configuration) -> some View {
        List { configuration.content }.listStyle(.insetGrouped)
    }
}

/// Controls in a column, each label leading its control, without row backgrounds.
public struct ColumnsFormStyle: FormStyle {
    public init() {}

    public func makeBody(configuration: ColumnsFormStyle.Configuration) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) { configuration.content }
                .padding()
        }
    }
}

/// The grouped style on iOS and Android.
public struct AutomaticFormStyle: FormStyle {
    public init() {}

    public func makeBody(configuration: AutomaticFormStyle.Configuration) -> some View {
        GroupedFormStyle().makeBody(configuration: configuration)
    }
}

extension FormStyle where Self == AutomaticFormStyle {
    public static var automatic: AutomaticFormStyle { .init() }
}

extension FormStyle where Self == ColumnsFormStyle {
    public static var columns: ColumnsFormStyle { .init() }
}

extension FormStyle where Self == GroupedFormStyle {
    public static var grouped: GroupedFormStyle { .init() }
}

extension Form where Content == FormStyleConfiguration.Content {
    /// A form from a style's configuration.
    public init(_ configuration: FormStyleConfiguration) { self.init { configuration.content } }
}

extension View {
    /// Sets the style of forms inside; `formStyle(_:)` calls it.
    func _formStyle<S: FormStyle>(_ style: S) -> some View {
        _controlStyle(_AnyControlStyle<FormStyleConfiguration> { style.makeBody(configuration: $0) })
    }
}

// MARK: Disclosure group styles

/// How disclosure groups look.
@MainActor @preconcurrency
public protocol DisclosureGroupStyle {
    associatedtype Body: View
    typealias Configuration = DisclosureGroupStyleConfiguration
    @ViewBuilder @MainActor @preconcurrency func makeBody(configuration: Self.Configuration) -> Self.Body
}

/// What a disclosure group style gets: the label, the content and whether it's shown.
public struct DisclosureGroupStyleConfiguration {
    @MainActor @preconcurrency public struct Label: _ConfigurationPart {
        let view: any View
        public typealias Body = Never
    }

    @MainActor @preconcurrency public struct Content: _ConfigurationPart {
        let view: any View
        public typealias Body = Never
    }

    public let label: DisclosureGroupStyleConfiguration.Label
    public let content: DisclosureGroupStyleConfiguration.Content
    @Binding public var isExpanded: Bool
}

/// The label with a chevron that turns when tapped, and the content under it while expanded.
public struct AutomaticDisclosureGroupStyle: DisclosureGroupStyle {
    public init() {}

    public func makeBody(configuration: AutomaticDisclosureGroupStyle.Configuration) -> some View {
        VStack(alignment: .leading) {
            Button { configuration.isExpanded.toggle() } label: {
                HStack {
                    configuration.label
                    Spacer(minLength: 0)
                    Image(systemName: configuration.isExpanded ? "chevron.down" : "chevron.right")
                }
            }
            if configuration.isExpanded { configuration.content }
        }
    }
}

extension DisclosureGroupStyle where Self == AutomaticDisclosureGroupStyle {
    public static var automatic: AutomaticDisclosureGroupStyle { .init() }
}

extension View {
    /// Sets the style of disclosure groups inside; `disclosureGroupStyle(_:)` calls it.
    func _disclosureGroupStyle<S: DisclosureGroupStyle>(_ style: S) -> some View {
        _controlStyle(_AnyControlStyle<DisclosureGroupStyleConfiguration> { style.makeBody(configuration: $0) })
    }
}

extension DisclosureGroup where Label == Text {
    public init(_ titleKey: LocalizedStringKey, isExpanded: Binding<Bool>, @ViewBuilder content: @escaping () -> Content) {
        self.init(isExpanded: isExpanded, content: content) { Text(titleKey) }
    }

    @_disfavoredOverload
    public init(_ titleResource: LocalizedStringResource, isExpanded: Binding<Bool>, @ViewBuilder content: @escaping () -> Content) {
        self.init(isExpanded: isExpanded, content: content) { Text(titleResource) }
    }

    @_disfavoredOverload
    public init<S: StringProtocol>(_ label: S, isExpanded: Binding<Bool>, @ViewBuilder content: @escaping () -> Content) {
        self.init(isExpanded: isExpanded, content: content) { Text(label) }
    }
}

// MARK: Text editor styles

/// How text editors look.
@MainActor @preconcurrency
public protocol TextEditorStyle {
    associatedtype Body: View
    typealias Configuration = TextEditorStyleConfiguration
    @ViewBuilder @MainActor @preconcurrency func makeBody(configuration: Self.Configuration) -> Self.Body
}

/// What a text editor style gets.
public struct TextEditorStyleConfiguration {}

/// The platform's text editor look.
public struct AutomaticTextEditorStyle: TextEditorStyle {
    public init() {}

    public func makeBody(configuration: AutomaticTextEditorStyle.Configuration) -> AutomaticTextEditorStyle.Body { Body() }

    /// The view the automatic style makes: the editor as the platform draws it.
    @MainActor @preconcurrency public struct Body: View {
        public var body: some View { EmptyView() }
    }
}

/// A text editor without a background or border.
public struct PlainTextEditorStyle: TextEditorStyle {
    public init() {}

    public func makeBody(configuration: PlainTextEditorStyle.Configuration) -> some View { EmptyView() }
}

extension TextEditorStyle where Self == AutomaticTextEditorStyle {
    public static var automatic: AutomaticTextEditorStyle { .init() }
}

extension TextEditorStyle where Self == PlainTextEditorStyle {
    public static var plain: PlainTextEditorStyle { .init() }
}
