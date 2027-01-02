// WidgetKit for Android: the timeline types a widget's provider works with, and `WidgetCenter`, which the app
// calls when its data changes. Android has no WidgetKit widgets (its home-screen widgets are app widgets, drawn
// with RemoteViews or Glance), so nothing asks a provider for its timeline and reloads do nothing.

@_exported import Foundation
@_exported import FoundationNetworking
@_exported import UIKitFoundationShims
// As on iOS, for the preview types (`Preview`, `PreviewTrait`) the widget `#Preview`s go with.
@_exported import DeveloperToolsSupport
import Intents

/// A widget's size class.
public enum WidgetFamily: Int, Hashable, Sendable, CustomStringConvertible, CustomDebugStringConvertible {
    case systemSmall
    case systemMedium
    case systemLarge
    case systemExtraLarge
    case systemExtraLargePortrait
    case accessoryCorner
    case accessoryCircular
    case accessoryRectangular
    case accessoryInline

    public var description: String {
        switch self {
        case .systemSmall: return "systemSmall"
        case .systemMedium: return "systemMedium"
        case .systemLarge: return "systemLarge"
        case .systemExtraLarge: return "systemExtraLarge"
        case .systemExtraLargePortrait: return "systemExtraLargePortrait"
        case .accessoryCorner: return "accessoryCorner"
        case .accessoryCircular: return "accessoryCircular"
        case .accessoryRectangular: return "accessoryRectangular"
        case .accessoryInline: return "accessoryInline"
        }
    }

    public var debugDescription: String { description }
}

/// What a widget shows at a point in time.
public protocol TimelineEntry {
    var date: Date { get }
    var relevance: TimelineEntryRelevance? { get }
}

extension TimelineEntry {
    public var relevance: TimelineEntryRelevance? { nil }
}

/// How relevant an entry is, for the system to rank widgets in a stack.
public struct TimelineEntryRelevance: Codable, Hashable, Sendable {
    public var score: Float
    public var duration: TimeInterval

    public init(score: Float, duration: TimeInterval = 0) {
        self.score = score
        self.duration = duration
    }

    private enum CodingKeys: String, CodingKey {
        case score, duration
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        score = try container.decode(Float.self, forKey: .score)
        duration = try container.decode(TimeInterval.self, forKey: .duration)
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(score, forKey: .score)
        try container.encode(duration, forKey: .duration)
    }

    public static func == (a: TimelineEntryRelevance, b: TimelineEntryRelevance) -> Bool {
        a.score == b.score && a.duration == b.duration
    }

    public func hash(into hasher: inout Hasher) {
        hasher.combine(score)
        hasher.combine(duration)
    }
}

/// When the system asks for a new timeline.
public struct TimelineReloadPolicy: Equatable, Sendable {
    enum Kind: Equatable, Sendable {
        case atEnd
        case never
        case after(Date)
    }

    let kind: Kind

    public static let atEnd = TimelineReloadPolicy(kind: .atEnd)
    public static let never = TimelineReloadPolicy(kind: .never)
    public static func after(_ date: Date) -> TimelineReloadPolicy { TimelineReloadPolicy(kind: .after(date)) }

    public static func == (a: TimelineReloadPolicy, b: TimelineReloadPolicy) -> Bool { a.kind == b.kind }
}

/// The entries a widget shows over time, and when to ask for more.
public struct Timeline<EntryType: TimelineEntry> {
    public let entries: [EntryType]
    public let policy: TimelineReloadPolicy

    public init(entries: [EntryType], policy: TimelineReloadPolicy) {
        self.entries = entries
        self.policy = policy
    }
}

extension Timeline: Sendable where EntryType: Sendable {}

/// What the system tells a provider about the widget it wants entries for.
public struct TimelineProviderContext: Sendable {
    public let family: WidgetFamily
    public let isPreview: Bool
    public let displaySize: CGSize

    /// A context for calling a provider directly, e.g. in a test.
    public init(family: WidgetFamily = .systemSmall, isPreview: Bool = false, displaySize: CGSize = .zero) {
        self.family = family
        self.isPreview = isPreview
        self.displaySize = displaySize
    }
}

/// Gives a widget its entries. Android never calls one: the app can, to fill an Android app widget.
public protocol TimelineProvider {
    associatedtype Entry: TimelineEntry
    typealias Context = TimelineProviderContext

    func placeholder(in context: Context) -> Entry
    func getSnapshot(in context: Context, completion: @escaping @Sendable (Entry) -> Void)
    func getTimeline(in context: Context, completion: @escaping @Sendable (Timeline<Entry>) -> Void)
    /// When the widget is relevant, for the system to suggest it. Nothing asks on Android.
    func relevance() async -> WidgetRelevance<Void>
}

extension TimelineProvider {
    /// No relevance: the widget isn't suggested by context.
    public func relevance() async -> WidgetRelevance<Void> { WidgetRelevance([]) }
}

/// A widget the user has added, as `WidgetCenter.getCurrentConfigurations` reports it.
public struct WidgetInfo: @unchecked Sendable {
    public let configuration: INIntent?
    public let family: WidgetFamily
    public let kind: String
}

extension WidgetInfo: Identifiable, Hashable, Equatable {
    public typealias ID = WidgetInfo

    /// The widget itself: two infos are the same widget when kind, family and configuration object match.
    public var id: WidgetInfo { self }

    public static func == (a: WidgetInfo, b: WidgetInfo) -> Bool {
        a.kind == b.kind && a.family == b.family && a.configuration === b.configuration
    }

    public func hash(into hasher: inout Hasher) {
        hasher.combine(kind)
        hasher.combine(family)
        hasher.combine(configuration.map(ObjectIdentifier.init))
    }
}

extension WidgetInfo: CustomDebugStringConvertible {
    public var debugDescription: String {
        "WidgetInfo(kind: \(kind), family: \(family)\(configuration.map { ", configuration: \(type(of: $0))" } ?? ""))"
    }
}

/// Tells the system the app's widgets have new data. Android has none to tell: reloads do nothing and no widgets
/// are configured.
public final class WidgetCenter: @unchecked Sendable {
    public static let shared = WidgetCenter()

    /// The keys of the `userInfo` of an activity a widget opens the app with.
    public struct UserInfoKey {
        public static let kind = "WGWidgetUserInfoKeyKind"
        public static let family = "WGWidgetUserInfoKeyFamily"
        /// The Live Activity a tap came from.
        public static let activityID = "WGWidgetUserInfoKeyActivityID"
    }

    private init() {}

    public func reloadTimelines(ofKind kind: String) {}
    public func reloadAllTimelines() {}
    public func invalidateConfigurationRecommendations() {}
    public func invalidateRelevance(ofKind kind: String) {}

    /// Calls back with no widgets, later, on a background queue.
    public func getCurrentConfigurations(_ completion: @escaping @Sendable (Result<[WidgetInfo], any Error>) -> Void) {
        DispatchQueue.global().async { completion(.success([])) }
    }

    public func currentConfigurations() async throws -> [WidgetInfo] { [] }

    /// The token for pushing widget reloads to this device: nil, as Android has no WidgetKit push service.
    public var currentPushInfo: WidgetPushInfo? {
        get async { nil }
    }
}
