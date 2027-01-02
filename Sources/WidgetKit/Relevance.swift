// Widget relevance: what a provider says about when its widget matters, for the system to suggest it in a stack or
// on a watch face. Android has no smart stacks, so nothing reads it; the values keep what they were made with, so a
// provider's `relevance()` can be tested.
import Intents

/// The situations a widget is relevant in, as a provider's `relevance()` gives them.
public struct WidgetRelevance<Configuration> {
    let attributes: [WidgetRelevanceAttribute<Configuration>]

    public init(_ attributes: [WidgetRelevanceAttribute<Configuration>]) {
        self.attributes = attributes
    }
}

/// One situation a widget is relevant in, for a configuration of it.
public struct WidgetRelevanceAttribute<Configuration> {
    let configuration: Configuration?
    let group: WidgetRelevanceGroup

    init(storing configuration: Configuration?, group: WidgetRelevanceGroup) {
        self.configuration = configuration
        self.group = group
    }
}

extension WidgetRelevanceAttribute where Configuration == () {
    /// The widget, in a relevance group.
    public init(group: WidgetRelevanceGroup) {
        self.init(storing: nil, group: group)
    }
}

extension WidgetRelevanceAttribute where Configuration: INIntent {
    /// A configuration of the widget, in a relevance group.
    public init(configuration: Configuration, group: WidgetRelevanceGroup) {
        self.init(storing: configuration, group: group)
    }
}

/// How relevant widgets are grouped when the system picks one to suggest.
public struct WidgetRelevanceGroup {
    enum Kind: Hashable {
        case automatic
        case ungrouped
        case named(String)
    }

    let kind: Kind

    /// A group of the app's own: one widget of the group is suggested at a time.
    public static func named(_ name: String) -> WidgetRelevanceGroup { WidgetRelevanceGroup(kind: .named(name)) }
    /// In no group: each widget is suggested on its own.
    public static let ungrouped = WidgetRelevanceGroup(kind: .ungrouped)
    /// Grouped as the system decides.
    public static let automatic = WidgetRelevanceGroup(kind: .automatic)
}

extension WidgetRelevanceGroup: @unchecked Sendable {}
