// How a widget is drawn and where: rendering modes, locations and mounting styles, the level of detail, and the
// sizes of Live Activities. On Android the app's own views are always drawn in full color, at their default level
// of detail, so these are the values the environment reports and modifiers take.
import Foundation

/// How the system draws a widget: in full color, tinted with one accent, or vibrant on the Lock Screen.
public struct WidgetRenderingMode: Equatable, CustomStringConvertible, Sendable {
    let name: String

    public static let fullColor = WidgetRenderingMode(name: "fullColor")
    public static let accented = WidgetRenderingMode(name: "accented")
    public static let vibrant = WidgetRenderingMode(name: "vibrant")

    public var description: String { name }

    public static func == (a: WidgetRenderingMode, b: WidgetRenderingMode) -> Bool { a.name == b.name }
}

/// How an image in an accented widget is drawn.
public struct WidgetAccentedRenderingMode: Hashable, Sendable {
    let name: String

    public static let accented = WidgetAccentedRenderingMode(name: "accented")
    public static let desaturated = WidgetAccentedRenderingMode(name: "desaturated")
    public static let accentedDesaturated = WidgetAccentedRenderingMode(name: "accentedDesaturated")
    public static let fullColor = WidgetAccentedRenderingMode(name: "fullColor")

    public static func == (a: WidgetAccentedRenderingMode, b: WidgetAccentedRenderingMode) -> Bool { a.name == b.name }
    public func hash(into hasher: inout Hasher) { hasher.combine(name) }
}

/// Where a widget can be shown, for `disfavoredLocations(_:for:)`.
public struct WidgetLocation: Sendable, Hashable {
    let name: String

    public static let homeScreen = WidgetLocation(name: "homeScreen")
    public static let lockScreen = WidgetLocation(name: "lockScreen")
    public static let standBy = WidgetLocation(name: "standBy")
    public static let iPhoneWidgetsOnMac = WidgetLocation(name: "iPhoneWidgetsOnMac")
    public static let carPlay = WidgetLocation(name: "carPlay")

    public static func == (a: WidgetLocation, b: WidgetLocation) -> Bool { a.name == b.name }
    public func hash(into hasher: inout Hasher) { hasher.combine(name) }
}

/// How a widget sits on a surface: raised from it or set into it.
public struct WidgetMountingStyle: Sendable, Hashable {
    let name: String

    public static let elevated = WidgetMountingStyle(name: "elevated")
    public static let recessed = WidgetMountingStyle(name: "recessed")

    public static func == (a: WidgetMountingStyle, b: WidgetMountingStyle) -> Bool { a.name == b.name }
    public func hash(into hasher: inout Hasher) { hasher.combine(name) }
}

/// How much detail a widget should show: less when it's seen from afar.
public struct LevelOfDetail: Equatable, Sendable {
    let name: String

    public static let `default` = LevelOfDetail(name: "default")
    public static let simplified = LevelOfDetail(name: "simplified")

    public static func == (a: LevelOfDetail, b: LevelOfDetail) -> Bool { a.name == b.name }
}

/// The size a Live Activity is shown at.
public enum ActivityFamily: Equatable, Hashable, Sendable {
    case small
    case medium
}

extension ActivityFamily: Codable, CustomStringConvertible, RawRepresentable {
    public typealias RawValue = Int

    public init?(rawValue: Int) {
        switch rawValue {
        case 0: self = .small
        case 1: self = .medium
        default: return nil
        }
    }

    public var rawValue: Int {
        switch self {
        case .small: 0
        case .medium: 1
        }
    }

    public var description: String {
        switch self {
        case .small: "small"
        case .medium: "medium"
        }
    }
}

/// Which presentation of a Live Activity a preview shows.
@preconcurrency public enum ActivityPreviewViewKind: Sendable {
    case content
    case dynamicIsland(ActivityPreviewViewKind.DynamicIslandPreviewViewState)

    /// The Dynamic Island presentation a preview shows.
    @preconcurrency public enum DynamicIslandPreviewViewState: Sendable {
        case compact
        case minimal
        case expanded

        public static func == (a: DynamicIslandPreviewViewState, b: DynamicIslandPreviewViewState) -> Bool {
            switch (a, b) {
            case (.compact, .compact), (.minimal, .minimal), (.expanded, .expanded): true
            default: false
            }
        }

        public func hash(into hasher: inout Hasher) {
            switch self {
            case .compact: hasher.combine(0)
            case .minimal: hasher.combine(1)
            case .expanded: hasher.combine(2)
            }
        }
    }
}

extension ActivityPreviewViewKind.DynamicIslandPreviewViewState: Equatable, Hashable {}

/// The activity type of a `NSUserActivity` an app is opened with from a Live Activity.
public let NSUserActivityTypeLiveActivity: String = "NSUserActivityTypeLiveActivity"
