// The widget declarations that need SwiftUI: `Widget`, `WidgetConfiguration`, `StaticConfiguration` and the
// widget modifiers on views. On iOS they're SwiftUI's own types, which WidgetKit builds on. WidgetKit's target
// depends on AndroidKit's SwiftUI (see docs/frameworks/app-extensions.md), which doesn't declare them, so they're
// declared here.

#if canImport(SwiftUI)
import SwiftUI

/// A widget's configuration: its kind, provider and view, and how it's offered. Main-actor isolated, as on iOS, so
/// the view closures a configuration takes are too.
@preconcurrency @MainActor
public protocol WidgetConfiguration {
    associatedtype Body: WidgetConfiguration
    var body: Body { get }
}

extension Never: WidgetConfiguration {
    public var body: Never { switch self {} }
}

/// A widget, as an extension's `@main` type declares it. Android never shows one.
@preconcurrency @MainActor
public protocol Widget {
    associatedtype Body: WidgetConfiguration
    init()
    var body: Body { get }
}

extension Widget {
    /// The entry point of a widget extension. Android has no widget extensions, so it makes the widget and returns.
    public static func main() {
        _ = Self().body
    }
}

/// A widget whose content needs no user configuration.
@preconcurrency @MainActor
public struct StaticConfiguration<Content: View>: WidgetConfiguration {
    public typealias Body = Never
    public let kind: String
    let content: Any

    public init<Provider: TimelineProvider>(
        kind: String, provider: Provider, @ViewBuilder content: @escaping (Provider.Entry) -> Content
    ) {
        self.kind = kind
        self.content = content
    }

    public var body: Never { fatalError("StaticConfiguration has no body") }
}

extension StaticConfiguration: @unchecked Sendable {}

/// A configuration's options, kept by type only: nothing reads them on Android.
extension WidgetConfiguration {
    public func supportedFamilies(_ families: [WidgetFamily]) -> some WidgetConfiguration { self }
    public func configurationDisplayName(_ displayName: Text) -> some WidgetConfiguration { self }
    public func configurationDisplayName(_ displayNameKey: LocalizedStringKey) -> some WidgetConfiguration { self }
    public func configurationDisplayName(_ displayName: LocalizedStringResource) -> some WidgetConfiguration { self }
    public func configurationDisplayName<S>(_ displayName: S) -> some WidgetConfiguration where S: StringProtocol { self }
    public func description(_ description: Text) -> some WidgetConfiguration { self }
    public func description(_ descriptionKey: LocalizedStringKey) -> some WidgetConfiguration { self }
    public func description(_ descriptionResource: LocalizedStringResource) -> some WidgetConfiguration { self }
    public func description<S>(_ description: S) -> some WidgetConfiguration where S: StringProtocol { self }
    public func contentMarginsDisabled() -> some WidgetConfiguration { self }
    public func disfavoredLocations(_ locations: [WidgetLocation], for families: [WidgetFamily]) -> some WidgetConfiguration {
        self
    }
    public func containerBackgroundRemovable(_ isRemovable: Bool = true) -> some WidgetConfiguration { self }
    public func promptsForUserConfiguration() -> some WidgetConfiguration { self }
    public func pushHandler(_ pushHandlerType: any WidgetPushHandler.Type) -> some WidgetConfiguration { self }
    public func supplementalActivityFamilies(_ families: [ActivityFamily]) -> some WidgetConfiguration { self }
    public func supportedMountingStyles(_ styles: [WidgetMountingStyle]) -> some WidgetConfiguration { self }
    /// Background URL session events for the widget: Android never wakes a widget for them, so the handler isn't
    /// called.
    public func onBackgroundURLSessionEvents(
        matching matchingString: String, _ urlSessionEvent: @escaping (String, @escaping () -> Void) -> Void
    ) -> some WidgetConfiguration {
        self
    }
    public func onBackgroundURLSessionEvents(
        matching matchingBlock: ((String) -> Bool)? = nil, _ urlSessionEvent: @escaping (String, @escaping () -> Void) -> Void
    ) -> some WidgetConfiguration {
        self
    }
}

/// Where a container background goes.
public struct ContainerBackgroundPlacement: Hashable, Sendable {
    let name: String
    public static let widget = ContainerBackgroundPlacement(name: "widget")
}

extension View {
    /// The URL the app opens with when the widget is tapped. Kept by nothing on Android.
    public func widgetURL(_ url: URL?) -> some View { self }

    /// The background a widget draws behind its content. On Android the view keeps its own background.
    public func containerBackground<Background: View>(
        for placement: ContainerBackgroundPlacement, alignment: Alignment = .center,
        @ViewBuilder content: () -> Background
    ) -> some View {
        self
    }
}

private struct WidgetFamilyKey: EnvironmentKey {
    static let defaultValue = WidgetFamily.systemSmall
}

extension EnvironmentValues {
    /// The family of the widget a view is in: always `.systemSmall` on Android, where views aren't in widgets.
    public var widgetFamily: WidgetFamily {
        get { self[WidgetFamilyKey.self] }
        set { self[WidgetFamilyKey.self] = newValue }
    }

    /// Whether the system draws the widget's container background: always true on Android.
    public var showsWidgetContainerBackground: Bool { true }

    /// How the widget is drawn: `.fullColor` unless a view sets it, as Android draws the app's views in full color.
    public var widgetRenderingMode: WidgetRenderingMode {
        get { self[WidgetRenderingModeKey.self] }
        set { self[WidgetRenderingModeKey.self] = newValue }
    }

    /// Whether an accessory widget's label is shown: false unless a view sets it.
    public var showsWidgetLabel: Bool {
        get { self[ShowsWidgetLabelKey.self] }
        set { self[ShowsWidgetLabelKey.self] = newValue }
    }

    /// How much detail to show: `.default` unless a view sets it.
    public var levelOfDetail: LevelOfDetail {
        get { self[LevelOfDetailKey.self] }
        set { self[LevelOfDetailKey.self] = newValue }
    }

    /// The margins a widget's content keeps from its edges: 16 points, Android's default app widget padding.
    public var widgetContentMargins: EdgeInsets { EdgeInsets(top: 16, leading: 16, bottom: 16, trailing: 16) }

    /// The size of the Live Activity a view is in: `.medium` unless a view sets it.
    public var activityFamily: ActivityFamily {
        get { self[ActivityFamilyKey.self] }
        set { self[ActivityFamilyKey.self] = newValue }
    }

    /// The Live Activity sizes a view may be shown at.
    public var supportedActivityFamilies: Set<ActivityFamily> {
        get { self[SupportedActivityFamiliesEnvironmentKey.self] }
        set { self[SupportedActivityFamiliesEnvironmentKey.self] = newValue }
    }

    /// Whether the system shows fewer Live Activity updates: false unless a view sets it.
    public var isActivityUpdateReduced: Bool {
        get { self[ActivityUpdateReducedKey.self] }
        set { self[ActivityUpdateReducedKey.self] = newValue }
    }

    /// Whether a Live Activity fills the screen, as in StandBy: never on Android.
    public var isActivityFullscreen: Bool { false }

    /// Whether the Dynamic Island is narrower than usual: false, as Android has no Dynamic Island.
    public var isDynamicIslandLimitedInWidth: Bool { false }
}

private struct WidgetRenderingModeKey: EnvironmentKey {
    static let defaultValue = WidgetRenderingMode.fullColor
}

private struct ShowsWidgetLabelKey: EnvironmentKey {
    static let defaultValue = false
}

private struct LevelOfDetailKey: EnvironmentKey {
    static let defaultValue = LevelOfDetail.default
}

private struct ActivityFamilyKey: EnvironmentKey {
    static let defaultValue = ActivityFamily.medium
}

private struct ActivityUpdateReducedKey: EnvironmentKey {
    static let defaultValue = false
}

/// The environment key of `supportedActivityFamilies`.
public struct SupportedActivityFamiliesEnvironmentKey: EnvironmentKey {
    public typealias Value = Set<ActivityFamily>
    /// Medium only, the size every Live Activity has.
    public static var defaultValue: Set<ActivityFamily> { [.medium] }
}

extension TimelineProviderContext {
    /// The values of environment properties the system will draw the widget with, when it draws it with more than
    /// one (e.g. several rendering modes).
    @dynamicMemberLookup public struct EnvironmentVariants {
        /// The variants of a property: nil when the widget is drawn with only its default, as always on Android.
        public subscript<T>(dynamicMember keyPath: WritableKeyPath<EnvironmentValues, T>) -> [T]? { self[keyPath] }

        public subscript<T>(keyPath: WritableKeyPath<EnvironmentValues, T>) -> [T]? { nil }
    }

    /// The environment variants: none on Android.
    public var environmentVariants: TimelineProviderContext.EnvironmentVariants { EnvironmentVariants() }
}

/// The translucent background accessory widgets draw behind their content, adapted to the widget's shape.
@preconcurrency @MainActor
public struct AccessoryWidgetBackground: View {
    public init() {}

    public var body: some View { Color.gray.opacity(0.25) }
}

extension AccessoryWidgetBackground: Sendable {}

// The modifiers of views in widgets, Live Activities and controls. They only change what the system draws around a
// widget, which Android doesn't draw: each returns the view unchanged.
extension View {
    /// Marks the view as part of the accent group of an accented widget.
    public func widgetAccentable(_ accentable: Bool = true) -> some View { self }

    /// Lets the view's content follow a curved edge (watch faces).
    public func widgetCurvesContent(_ curvesContent: Bool = true) -> some View { self }

    /// The label an accessory widget shows next to the view.
    public func widgetLabel<Label: View>(@ViewBuilder label: () -> Label) -> some View { self }
    public func widgetLabel(_ labelKey: LocalizedStringKey) -> some View { self }
    @_disfavoredOverload public func widgetLabel(_ label: LocalizedStringResource) -> some View { self }
    @_disfavoredOverload public func widgetLabel<S: StringProtocol>(_ label: S) -> some View { self }

    /// The background tint of a Live Activity on the Lock Screen.
    public func activityBackgroundTint(_ color: Color?) -> some View { self }
    /// The color of the system's action button on a Live Activity.
    public func activitySystemActionForegroundColor(_ color: Color?) -> some View { self }

    /// The hint a control shows while its action runs.
    public func controlWidgetActionHint(_ hint: Text) -> some View { self }
    public func controlWidgetActionHint(_ hintKey: LocalizedStringKey) -> some View { self }
    @_disfavoredOverload public func controlWidgetActionHint(_ hint: LocalizedStringResource) -> some View { self }
    @_disfavoredOverload public func controlWidgetActionHint<S: StringProtocol>(_ hint: S) -> some View { self }

    /// The status a control shows after its action.
    public func controlWidgetStatus(_ status: Text) -> some View { self }
    public func controlWidgetStatus(_ statusKey: LocalizedStringKey) -> some View { self }
    @_disfavoredOverload public func controlWidgetStatus(_ status: LocalizedStringResource) -> some View { self }
    @_disfavoredOverload public func controlWidgetStatus<S: StringProtocol>(_ status: S) -> some View { self }
}

extension Image {
    /// How the image is drawn in an accented widget: the image is drawn as is on Android.
    public func widgetAccentedRenderingMode(_ renderingMode: WidgetAccentedRenderingMode?) -> some View { self }
}
#endif
