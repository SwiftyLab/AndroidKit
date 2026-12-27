// The environment values SwiftUI defines: appearance, text size, layout direction, size classes, text styling,
// actions and accessibility settings.
import UIKit

// MARK: Value types

/// Light or dark appearance.
public enum ColorScheme: CaseIterable, Hashable, Sendable {
    case light, dark

    public init?(_ style: UIUserInterfaceStyle) {
        switch style {
        case .light: self = .light
        case .dark: self = .dark
        default: return nil
        }
    }
}

extension UIUserInterfaceStyle {
    public init(_ colorScheme: ColorScheme?) {
        switch colorScheme {
        case .light?: self = .light
        case .dark?: self = .dark
        case nil: self = .unspecified
        }
    }
}

extension UIAccessibilityContrast {
    public init(_ colorSchemeContrast: ColorSchemeContrast?) {
        switch colorSchemeContrast {
        case .standard?: self = .normal
        case .increased?: self = .high
        case nil: self = .unspecified
        }
    }
}

extension UILegibilityWeight {
    public init(_ legibilityWeight: LegibilityWeight?) {
        switch legibilityWeight {
        case .regular?: self = .regular
        case .bold?: self = .bold
        case nil: self = .unspecified
        }
    }
}

/// Normal or increased contrast.
public enum ColorSchemeContrast: CaseIterable, Hashable, Sendable {
    case standard, increased
}

/// The user's text size.
public enum DynamicTypeSize: Hashable, Comparable, CaseIterable, Sendable {
    case xSmall, small, medium, large, xLarge, xxLarge, xxxLarge
    case accessibility1, accessibility2, accessibility3, accessibility4, accessibility5

    /// Whether it's one of the accessibility sizes.
    public var isAccessibilitySize: Bool { self >= .accessibility1 }

    public static func < (lhs: DynamicTypeSize, rhs: DynamicTypeSize) -> Bool {
        allCases.firstIndex(of: lhs)! < allCases.firstIndex(of: rhs)!
    }

    var category: UIContentSizeCategory {
        switch self {
        case .xSmall: .extraSmall
        case .small: .small
        case .medium: .medium
        case .large: .large
        case .xLarge: .extraLarge
        case .xxLarge: .extraExtraLarge
        case .xxxLarge: .extraExtraExtraLarge
        case .accessibility1: .accessibilityMedium
        case .accessibility2: .accessibilityLarge
        case .accessibility3: .accessibilityExtraLarge
        case .accessibility4: .accessibilityExtraExtraLarge
        case .accessibility5: .accessibilityExtraExtraExtraLarge
        }
    }

    public init?(_ category: UIContentSizeCategory) {
        guard let size = DynamicTypeSize.allCases.first(where: { $0.category == category }) else { return nil }
        self = size
    }
}

/// The user's text size, by its older name.
public enum ContentSizeCategory: Hashable, CaseIterable, Sendable {
    case extraSmall, small, medium, large, extraLarge, extraExtraLarge, extraExtraExtraLarge
    case accessibilityMedium, accessibilityLarge, accessibilityExtraLarge, accessibilityExtraExtraLarge, accessibilityExtraExtraExtraLarge

    public var isAccessibilityCategory: Bool { DynamicTypeSize(self).isAccessibilitySize }
}

extension DynamicTypeSize {
    public init(_ category: ContentSizeCategory) {
        self = DynamicTypeSize.allCases[ContentSizeCategory.allCases.firstIndex(of: category)!]
    }
}

extension ContentSizeCategory {
    init(_ size: DynamicTypeSize) { self = ContentSizeCategory.allCases[DynamicTypeSize.allCases.firstIndex(of: size)!] }
}

extension UIContentSizeCategory {
    /// UIKit's category for a SwiftUI text size, e.g. for a `UITraitCollection(preferredContentSizeCategory:)`.
    public init(_ dynamicTypeSize: DynamicTypeSize) { self = dynamicTypeSize.category }
    /// UIKit's category for a SwiftUI size category.
    public init(_ sizeCategory: ContentSizeCategory) { self = DynamicTypeSize(sizeCategory).category }
}

/// Compact or regular width or height.
public enum UserInterfaceSizeClass: Hashable, Sendable {
    case compact, regular

    public init?(_ sizeClass: UIUserInterfaceSizeClass) {
        switch sizeClass {
        case .compact: self = .compact
        case .regular: self = .regular
        default: return nil
        }
    }
}

extension UIUserInterfaceSizeClass {
    public init(_ sizeClass: UserInterfaceSizeClass?) {
        switch sizeClass {
        case .compact?: self = .compact
        case .regular?: self = .regular
        case nil: self = .unspecified
        }
    }
}

/// Left to right or right to left.
public enum LayoutDirection: Hashable, CaseIterable, Sendable {
    case leftToRight, rightToLeft
}

/// How lines of text line up.
public enum TextAlignment: Hashable, CaseIterable, Sendable {
    case leading, center, trailing
}

/// Normal or bold text, as the user chose.
public enum LegibilityWeight: Hashable, Sendable {
    case regular, bold
}

/// Whether the app is in front.
public enum ScenePhase: Comparable, Hashable, Sendable {
    case background, inactive, active

    private var rank: Int {
        switch self {
        case .background: 0
        case .inactive: 1
        case .active: 2
        }
    }

    public static func < (lhs: ScenePhase, rhs: ScenePhase) -> Bool { lhs.rank < rhs.rank }
}

/// Why content is redacted (shown as placeholders).
public struct RedactionReasons: OptionSet, Sendable {
    public let rawValue: Int
    public init(rawValue: Int) { self.rawValue = rawValue }
    public static let placeholder = RedactionReasons(rawValue: 1)
    public static let privacy = RedactionReasons(rawValue: 2)
    public static let invalidated = RedactionReasons(rawValue: 4)
}

/// The size of controls.
public enum ControlSize: CaseIterable, Hashable, Sendable {
    case mini, small, regular, large, extraLarge
}

/// Opens a URL: the environment's `openURL`.
public struct OpenURLAction {
    /// What a handler did with the URL.
    public struct Result {
        let handled: Bool
        let url: URL?
        var prefersInApp = false
        public static let handled = Result(handled: true, url: nil)
        public static let discarded = Result(handled: true, url: nil)
        public static let systemAction = Result(handled: false, url: nil)
        public static func systemAction(_ url: URL) -> Result { Result(handled: false, url: url) }
    }

    let handler: (URL) -> Result

    public init(handler: @escaping (URL) -> Result) { self.handler = handler }

    @preconcurrency @MainActor public func callAsFunction(_ url: URL) {
        let result = handler(url)
        if !result.handled { UIApplication.shared.open(result.url ?? url) }
    }

    @preconcurrency @MainActor public func callAsFunction(_ url: URL, completion: @escaping (Bool) -> Void) {
        let result = handler(url)
        if !result.handled {
            UIApplication.shared.open(result.url ?? url, options: [:], completionHandler: completion)
        } else {
            completion(true)
        }
    }
}

/// Dismisses the presented view or pops the pushed one this view is in: the environment's `dismiss`.
public struct DismissAction {
    let action: @MainActor () -> Void
    /// What the action dismisses, so the same action made again compares as unchanged in the environment.
    var owner: ObjectIdentifier?
    @preconcurrency @MainActor public func callAsFunction() { action() }
}

extension DismissAction: _SameValueComparable {
    func _isSame(as other: Any) -> Bool {
        guard let other = other as? DismissAction, let owner else { return false }
        return owner == other.owner
    }
}

/// Whether a view is presented, and a way to dismiss it (the older form of `dismiss`).
public struct PresentationMode {
    public var isPresented: Bool
    let dismissAction: @MainActor () -> Void
    @preconcurrency @MainActor public mutating func dismiss() { dismissAction() }
}

// MARK: Keys

enum _FontKey: EnvironmentKey { static var defaultValue: Font? { nil } }
enum _ForegroundStyleKey: EnvironmentKey { static var defaultValue: AnyShapeStyle? { nil } }
enum _BackgroundStyleKey: EnvironmentKey { static var defaultValue: AnyShapeStyle? { nil } }
enum _TintKey: EnvironmentKey { static var defaultValue: AnyShapeStyle? { nil } }
/// The UIKit tint the hosting view inherits (its `tintColor`), which SwiftUI's default tint and `Color.accentColor` follow.
enum _HostTintKey: EnvironmentKey { nonisolated(unsafe) static var defaultValue: UIColor? { nil } }
enum _MultilineTextAlignmentKey: EnvironmentKey { static var defaultValue: TextAlignment { .leading } }
enum _LineLimitKey: EnvironmentKey { static var defaultValue: Int? { nil } }
enum _TruncationModeKey: EnvironmentKey { static var defaultValue: Text.TruncationMode { .tail } }
enum _MinimumScaleFactorKey: EnvironmentKey { static var defaultValue: CGFloat { 1 } }
enum _LineSpacingKey: EnvironmentKey { static var defaultValue: CGFloat { 0 } }
enum _LineHeightMultipleKey: EnvironmentKey { static var defaultValue: CGFloat { 0 } }
enum _TextScaleKey: EnvironmentKey { static var defaultValue: Text.Scale { .default } }
enum _TextCaseKey: EnvironmentKey { static var defaultValue: Text.Case? { nil } }
enum _ColorSchemeKey: EnvironmentKey { static var defaultValue: ColorScheme { .light } }
enum _ColorSchemeContrastKey: EnvironmentKey { static var defaultValue: ColorSchemeContrast { .standard } }
enum _DynamicTypeSizeKey: EnvironmentKey { static var defaultValue: DynamicTypeSize { .large } }
enum _LayoutDirectionKey: EnvironmentKey { static var defaultValue: LayoutDirection { .leftToRight } }
enum _HorizontalSizeClassKey: EnvironmentKey { static var defaultValue: UserInterfaceSizeClass? { .compact } }
enum _VerticalSizeClassKey: EnvironmentKey { static var defaultValue: UserInterfaceSizeClass? { .regular } }
enum _DisplayScaleKey: EnvironmentKey { static var defaultValue: CGFloat { 1 } }
enum _LocaleKey: EnvironmentKey { static var defaultValue: Locale { .current } }
enum _CalendarKey: EnvironmentKey { static var defaultValue: Calendar { .current } }
enum _TimeZoneKey: EnvironmentKey { static var defaultValue: TimeZone { .current } }
enum _IsEnabledKey: EnvironmentKey { static var defaultValue: Bool { true } }
enum _LegibilityWeightKey: EnvironmentKey { static var defaultValue: LegibilityWeight? { .regular } }
enum _ScenePhaseKey: EnvironmentKey { static var defaultValue: ScenePhase { .active } }
enum _RedactionReasonsKey: EnvironmentKey { static var defaultValue: RedactionReasons { [] } }
enum _ControlSizeKey: EnvironmentKey { static var defaultValue: ControlSize { .regular } }
enum _OpenURLKey: EnvironmentKey {
    static var defaultValue: OpenURLAction { OpenURLAction { _ in .systemAction } }
}
enum _DismissKey: EnvironmentKey { static var defaultValue: DismissAction { DismissAction {} } }
enum _IsPresentedKey: EnvironmentKey { static var defaultValue: Bool { false } }
enum _AccessibilityKey: EnvironmentKey { static var defaultValue: AccessibilitySettings { AccessibilitySettings() } }
enum _TraitCollectionKey: EnvironmentKey { static var defaultValue: UITraitCollection? { nil } }
enum _IsFocusedKey: EnvironmentKey { static var defaultValue: Bool { false } }
enum _ImageScaleKey: EnvironmentKey { static var defaultValue: Image.Scale { .medium } }
/// Nil for the theme's: 44 points in iOS's, 56 in Material's.
enum _DefaultMinListRowHeightKey: EnvironmentKey { static var defaultValue: CGFloat? { nil } }
enum _IsSearchingKey: EnvironmentKey { static var defaultValue: Bool { false } }

/// The accessibility settings in the environment, read from UIKit when a host is made.
struct AccessibilitySettings {
    var enabled = false
    var voiceOverEnabled = false
    var reduceMotion = false
    var reduceTransparency = false
    var differentiateWithoutColor = false
    var invertColors = false
    var boldText = false
    var switchControlEnabled = false
}

extension EnvironmentValues {
    public var font: Font? {
        get { self[_FontKey.self] }
        set { self[_FontKey.self] = newValue }
    }
    public var multilineTextAlignment: TextAlignment {
        get { self[_MultilineTextAlignmentKey.self] }
        set { self[_MultilineTextAlignmentKey.self] = newValue }
    }
    public var lineLimit: Int? {
        get { self[_LineLimitKey.self] }
        set { self[_LineLimitKey.self] = newValue }
    }
    public var truncationMode: Text.TruncationMode {
        get { self[_TruncationModeKey.self] }
        set { self[_TruncationModeKey.self] = newValue }
    }
    public var minimumScaleFactor: CGFloat {
        get { self[_MinimumScaleFactorKey.self] }
        set { self[_MinimumScaleFactorKey.self] = newValue }
    }
    public var lineSpacing: CGFloat {
        get { self[_LineSpacingKey.self] }
        set { self[_LineSpacingKey.self] = newValue }
    }
    /// Each line's height as a multiple of the font's, as `NSParagraphStyle.lineHeightMultiple`: 0 (the default)
    /// keeps the font's. Underscored and undocumented on iOS too; text in the environment applies it.
    public var _lineHeightMultiple: CGFloat {
        get { self[_LineHeightMultipleKey.self] }
        set { self[_LineHeightMultipleKey.self] = newValue }
    }
    /// The text scale `textScale(_:isEnabled:)` gives the text inside.
    var _textScale: Text.Scale {
        get { self[_TextScaleKey.self] }
        set { self[_TextScaleKey.self] = newValue }
    }
    public var textCase: Text.Case? {
        get { self[_TextCaseKey.self] }
        set { self[_TextCaseKey.self] = newValue }
    }
    public var colorScheme: ColorScheme {
        get { self[_ColorSchemeKey.self] }
        set { self[_ColorSchemeKey.self] = newValue }
    }
    public var colorSchemeContrast: ColorSchemeContrast {
        get { self[_ColorSchemeContrastKey.self] }
        set { self[_ColorSchemeContrastKey.self] = newValue }
    }
    public var dynamicTypeSize: DynamicTypeSize {
        get { self[_DynamicTypeSizeKey.self] }
        set { self[_DynamicTypeSizeKey.self] = newValue }
    }
    public var sizeCategory: ContentSizeCategory {
        get { ContentSizeCategory(dynamicTypeSize) }
        set { dynamicTypeSize = DynamicTypeSize(newValue) }
    }
    public var layoutDirection: LayoutDirection {
        get { self[_LayoutDirectionKey.self] }
        set { self[_LayoutDirectionKey.self] = newValue }
    }
    public var horizontalSizeClass: UserInterfaceSizeClass? {
        get { self[_HorizontalSizeClassKey.self] }
        set { self[_HorizontalSizeClassKey.self] = newValue }
    }
    public var verticalSizeClass: UserInterfaceSizeClass? {
        get { self[_VerticalSizeClassKey.self] }
        set { self[_VerticalSizeClassKey.self] = newValue }
    }
    public var displayScale: CGFloat {
        get { self[_DisplayScaleKey.self] }
        set { self[_DisplayScaleKey.self] = newValue }
    }
    public var pixelLength: CGFloat { 1 / max(displayScale, 1) }
    public var locale: Locale {
        get { self[_LocaleKey.self] }
        set { self[_LocaleKey.self] = newValue }
    }
    public var calendar: Calendar {
        get { self[_CalendarKey.self] }
        set { self[_CalendarKey.self] = newValue }
    }
    public var timeZone: TimeZone {
        get { self[_TimeZoneKey.self] }
        set { self[_TimeZoneKey.self] = newValue }
    }
    public var isEnabled: Bool {
        get { self[_IsEnabledKey.self] }
        set { self[_IsEnabledKey.self] = newValue }
    }
    public var legibilityWeight: LegibilityWeight? {
        get { self[_LegibilityWeightKey.self] }
        set { self[_LegibilityWeightKey.self] = newValue }
    }
    public var scenePhase: ScenePhase {
        get { self[_ScenePhaseKey.self] }
        set { self[_ScenePhaseKey.self] = newValue }
    }
    public var redactionReasons: RedactionReasons {
        get { self[_RedactionReasonsKey.self] }
        set { self[_RedactionReasonsKey.self] = newValue }
    }
    public var controlSize: ControlSize {
        get { self[_ControlSizeKey.self] }
        set { self[_ControlSizeKey.self] = newValue }
    }
    public var openURL: OpenURLAction {
        get { self[_OpenURLKey.self] }
        set { self[_OpenURLKey.self] = newValue }
    }
    public var dismiss: DismissAction {
        get { self[_DismissKey.self] }
        set { self[_DismissKey.self] = newValue }
    }
    public var isPresented: Bool {
        get { self[_IsPresentedKey.self] }
        set { self[_IsPresentedKey.self] = newValue }
    }
    public var presentationMode: Binding<PresentationMode> {
        let isPresented = isPresented, dismiss = dismiss
        return .constant(PresentationMode(isPresented: isPresented, dismissAction: { dismiss() }))
    }
    public var isFocused: Bool {
        get { self[_IsFocusedKey.self] }
        set { self[_IsFocusedKey.self] = newValue }
    }
    public var imageScale: Image.Scale {
        get { self[_ImageScaleKey.self] }
        set { self[_ImageScaleKey.self] = newValue }
    }
    public var defaultMinListRowHeight: CGFloat {
        get { self[_DefaultMinListRowHeightKey.self] ?? traitCollection.theme._control(\.list).height }
        set { self[_DefaultMinListRowHeightKey.self] = newValue }
    }
    public var isSearching: Bool { self[_IsSearchingKey.self] }

    var accessibility: AccessibilitySettings {
        get { self[_AccessibilityKey.self] }
        set { self[_AccessibilityKey.self] = newValue }
    }
    public var accessibilityEnabled: Bool {
        get { accessibility.enabled }
        set { accessibility.enabled = newValue }
    }
    public var accessibilityVoiceOverEnabled: Bool { accessibility.voiceOverEnabled }
    public var accessibilityReduceMotion: Bool { accessibility.reduceMotion }
    public var accessibilityReduceTransparency: Bool { accessibility.reduceTransparency }
    public var accessibilityDifferentiateWithoutColor: Bool { accessibility.differentiateWithoutColor }
    public var accessibilityInvertColors: Bool { accessibility.invertColors }
    public var accessibilitySwitchControlEnabled: Bool { accessibility.switchControlEnabled }

    // MARK: Internal styling

    var foregroundStyle: AnyShapeStyle? {
        get { self[_ForegroundStyleKey.self] }
        set { self[_ForegroundStyleKey.self] = newValue }
    }
    var withoutForegroundStyle: EnvironmentValues {
        var copy = self
        copy.foregroundStyle = nil
        return copy
    }
    public var backgroundStyle: AnyShapeStyle? {
        get { self[_BackgroundStyleKey.self] }
        set { self[_BackgroundStyleKey.self] = newValue }
    }
    var tint: AnyShapeStyle? {
        get { self[_TintKey.self] }
        set { self[_TintKey.self] = newValue }
    }
    var hostTint: UIColor? {
        get { self[_HostTintKey.self] }
        set { self[_HostTintKey.self] = newValue }
    }

    /// The traits of the host, with this environment's appearance, text size, size classes and direction.
    var traitCollection: UITraitCollection {
        if let traits = storage.traits { return traits }
        let base = self[_TraitCollectionKey.self] ?? UITraitCollection()
        let traits = UITraitCollection(traitsFrom: [
            base,
            UITraitCollection(userInterfaceStyle: UIUserInterfaceStyle(colorScheme)),
            UITraitCollection(preferredContentSizeCategory: dynamicTypeSize.category),
            UITraitCollection(horizontalSizeClass: UIUserInterfaceSizeClass(horizontalSizeClass)),
            UITraitCollection(verticalSizeClass: UIUserInterfaceSizeClass(verticalSizeClass)),
            UITraitCollection(layoutDirection: layoutDirection == .rightToLeft ? .rightToLeft : .leftToRight),
        ])
        storage.traits = traits
        return traits
    }

    var hostTraits: UITraitCollection? {
        get { self[_TraitCollectionKey.self] }
        set { self[_TraitCollectionKey.self] = newValue }
    }

    /// The color text and plain shapes use: the foreground style's, or the label color.
    var foregroundColor: UIColor {
        if let style = foregroundStyle { return style._resolve(in: withoutForegroundStyle).color }
        return UIColor.label.resolvedColor(with: traitCollection)
    }

    /// The tint: the tint set in the environment, or the accent color.
    var tintColor: UIColor {
        if let tint { return tint._resolve(in: self).color }
        return accentTintColor
    }

    /// The accent color: as on iOS, the tint the hosting view inherits in UIKit, or the app's.
    var accentTintColor: UIColor { (hostTint ?? UIColor.tintColor).resolvedColor(with: traitCollection) }

    /// The environment of a host with `traits`.
    mutating func adopt(_ traits: UITraitCollection) {
        hostTraits = traits
        colorScheme = ColorScheme(traits.userInterfaceStyle) ?? .light
        if let size = DynamicTypeSize(traits.preferredContentSizeCategory) { dynamicTypeSize = size }
        horizontalSizeClass = UserInterfaceSizeClass(traits.horizontalSizeClass) ?? .compact
        verticalSizeClass = UserInterfaceSizeClass(traits.verticalSizeClass) ?? .regular
        layoutDirection = traits.layoutDirection == .rightToLeft ? .rightToLeft : .leftToRight
        if traits.displayScale > 0 { displayScale = traits.displayScale }
        colorSchemeContrast = traits.accessibilityContrast == .high ? .increased : .standard
        legibilityWeight = traits.legibilityWeight == .bold ? .bold : .regular
    }
}
