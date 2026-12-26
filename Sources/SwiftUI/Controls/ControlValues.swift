// Small value types that controls, text and containers take: directions, prominences, sizing choices, edit modes
// and text input options.
import Foundation
import UIKit

// MARK: Builders and wrappers

/// The result builder views are written with; another name for `ViewBuilder`.
public typealias ContentBuilder = ViewBuilder

/// Content that shows nothing; another name for `EmptyView`.
public typealias EmptyContent = EmptyView

/// A fixed list of content values, as a builder makes from several statements.
public struct TupleContent<each Content> {
    public var content: (repeat each Content)

    public init(_ content: (repeat each Content)) { self.content = content }

    public init(_ content: repeat each Content) { self.content = (repeat each content) }
}

extension TupleContent: View where repeat each Content: View {
    public typealias Body = Never
    public var body: Never { fatalError("TupleContent is a primitive view and has no body") }
}

extension TupleContent: _PrimitiveView where repeat each Content: View {
    func _makeNode() -> ViewNode { ContentNode() }
}

extension TupleContent: _ContentProviding where repeat each Content: View {
    var anyContent: any View {
        var children: [any View] = []
        repeat children.append(each content)
        return TupleView(content, children: children)
    }
}

extension TupleContent: @unchecked Sendable where repeat each Content: Sendable {}

/// A view that updates only when its content changes by `==`.
public struct EquatableView<Content: Equatable & View>: View, Equatable {
    public var content: Content

    public init(content: Content) { self.content = content }

    public var body: Content { content }

    nonisolated public static func == (lhs: EquatableView<Content>, rhs: EquatableView<Content>) -> Bool {
        MainActor.assumeIsolated { lhs.content == rhs.content }
    }
}

/// A view that runs an action for each value a publisher sends while the view is shown.
public struct SubscriptionView<PublisherType: Publisher, Content: View>: View where PublisherType.Failure == Never {
    public var content: Content
    public var publisher: PublisherType
    public var action: (PublisherType.Output) -> Void

    public init(content: Content, publisher: PublisherType, action: @escaping (PublisherType.Output) -> Void) {
        self.content = content
        self.publisher = publisher
        self.action = action
    }

    public var body: some View { content.onReceive(publisher, perform: action) }
}

// MARK: Directions

/// A direction along the horizontal axis.
public enum HorizontalDirection: Int8, CaseIterable, Codable, Hashable, Sendable {
    case leading
    case trailing

    /// A set of horizontal directions.
    public struct Set: OptionSet, Hashable, Sendable {
        public let rawValue: Int8
        public init(rawValue: Int8) { self.rawValue = rawValue }
        public init(_ direction: HorizontalDirection) { self.init(rawValue: 1 << direction.rawValue) }
        public static let leading = Set(.leading)
        public static let trailing = Set(.trailing)
        public static let all: Set = [.leading, .trailing]
    }
}

/// A direction along the vertical axis.
public enum VerticalDirection: Int8, CaseIterable, Codable, Hashable, Sendable {
    case up
    case down

    /// A set of vertical directions.
    public struct Set: OptionSet, Hashable, Sendable {
        public let rawValue: Int8
        public init(rawValue: Int8) { self.rawValue = rawValue }
        public init(_ direction: VerticalDirection) { self.init(rawValue: 1 << direction.rawValue) }
        public static let up = Set(.up)
        public static let down = Set(.down)
        public static let all: Set = [.up, .down]
    }
}

// RectangleCornerInsets is in Graphics/GeometryValues.swift.

// MARK: Prominence and sizing

/// How much a badge stands out.
public struct BadgeProminence: Hashable, Sendable {
    let level: Int
    public static let decreased = BadgeProminence(level: -1)
    public static let standard = BadgeProminence(level: 0)
    public static let increased = BadgeProminence(level: 1)
}

/// How much a background stands out from what's behind it.
public struct BackgroundProminence: Hashable, Sendable {
    let level: Int
    public static let standard = BackgroundProminence(level: 0)
    public static let increased = BackgroundProminence(level: 1)
}

/// How a button sizes itself in the space it's offered.
public struct ButtonSizing: Hashable, Sendable {
    let kind: Int
    public static var automatic: ButtonSizing { ButtonSizing(kind: 0) }
    public static var flexible: ButtonSizing { ButtonSizing(kind: 1) }
    public static var fitted: ButtonSizing { ButtonSizing(kind: 2) }
}

/// How a spacer sizes itself.
public struct SpacerSizing: Sendable {
    let isFlexible: Bool
    public static let flexible = SpacerSizing(isFlexible: true)
    public static let fixed = SpacerSizing(isFlexible: false)
}

/// The tint of a list row's content.
public struct ListItemTint: Sendable {
    let color: Color?
    let isFixed: Bool

    public static func fixed(_ tint: Color) -> ListItemTint { ListItemTint(color: tint, isFixed: true) }
    public static func preferred(_ tint: Color) -> ListItemTint { ListItemTint(color: tint, isFixed: false) }
    public static let monochrome = ListItemTint(color: nil, isFixed: true)
}

/// The space between sections of a list.
public struct ListSectionSpacing: Sendable {
    /// The spacing in points, or nil for the list's own.
    let spacing: CGFloat?
    public static let `default` = ListSectionSpacing(spacing: nil)
    public static let compact = ListSectionSpacing(spacing: 8)
    public static func custom(_ spacing: CGFloat) -> ListSectionSpacing { ListSectionSpacing(spacing: spacing) }
}

/// The size of rows in a sidebar.
public enum SidebarRowSize: Hashable, Sendable {
    case small
    case medium
    case large
}

// MARK: Editing

/// Whether a view's content can be edited.
public enum EditMode: Hashable, Sendable {
    case inactive
    case transient
    case active

    /// Whether this is an editing mode: transient or active.
    public var isEditing: Bool { self != .inactive }
}

/// The edits a list's rows allow: deleting and moving.
public struct EditActions<Data>: OptionSet, Sendable {
    public let rawValue: Int
    public init(rawValue: Int) { self.rawValue = rawValue }

    /// No edit actions; with a collection that can be changed, every action it supports.
    public static var all: EditActions<Data> { EditActions(rawValue: 0) }
}

extension EditActions where Data: RangeReplaceableCollection {
    /// Rows can be deleted.
    public static var delete: EditActions<Data> { EditActions(rawValue: 1) }
    public static var all: EditActions<Data> { delete }
}

extension EditActions where Data: MutableCollection {
    /// Rows can be moved.
    public static var move: EditActions<Data> { EditActions(rawValue: 2) }
    public static var all: EditActions<Data> { move }
}

extension EditActions where Data: MutableCollection & RangeReplaceableCollection {
    public static var all: EditActions<Data> { [.delete, .move] }
}

// MARK: Text input options

/// The language text is laid out for.
public struct TypesettingLanguage: Equatable, Sendable {
    /// The language, or nil to follow the text's own.
    let language: Locale.Language?
    public static let automatic = TypesettingLanguage(language: nil)
    public static func explicit(_ language: Locale.Language) -> TypesettingLanguage { TypesettingLanguage(language: language) }
}

/// How much a text view offers system writing tools.
public struct WritingToolsBehavior: Hashable, Sendable {
    let kind: Int
    public static let automatic = WritingToolsBehavior(kind: 0)
    public static let complete = WritingToolsBehavior(kind: 1)
    public static let limited = WritingToolsBehavior(kind: 2)
    public static let disabled = WritingToolsBehavior(kind: 3)
}

/// What starts inline dictation.
public struct TextInputDictationActivation: Equatable, Sendable {
    let kind: Int
    public static let onSelect = TextInputDictationActivation(kind: 0)
    public static let onLook = TextInputDictationActivation(kind: 1)
}

/// How dictation works in a text field.
public struct TextInputDictationBehavior: Equatable, Sendable {
    let activation: TextInputDictationActivation?
    public static let automatic = TextInputDictationBehavior(activation: nil)
    public static func inline(activation: TextInputDictationActivation) -> TextInputDictationBehavior {
        TextInputDictationBehavior(activation: activation)
    }
}

/// Where text formatting controls are shown.
public struct TextInputFormattingControlPlacement: Sendable {
    /// A set of placements.
    public struct Set: OptionSet, Sendable {
        public let rawValue: UInt
        public init(rawValue: UInt) { self.rawValue = rawValue }
        public static let contextMenu = Set(rawValue: 1)
        public static let inputAssistant = Set(rawValue: 2)
        public static let all: Set = [.contextMenu, .inputAssistant]
        public static let `default`: Set = .all
    }
}

/// Which side of a line break an insertion point belongs to.
public enum TextSelectionAffinity: Hashable, Sendable {
    case automatic
    case upstream
    case downstream
}

/// The selected ranges of a string, or an insertion point.
public struct TextSelection: Hashable {
    /// One range, or several.
    public enum Indices: Hashable {
        case selection(Range<String.Index>)
        case multiSelection(RangeSet<String.Index>)
    }

    public var indices: TextSelection.Indices
    public var affinity: TextSelectionAffinity { .automatic }

    public init(range: Range<String.Index>) { indices = .selection(range) }

    public init(ranges: RangeSet<String.Index>) { indices = .multiSelection(ranges) }

    public init(insertionPoint: String.Index) { indices = .selection(insertionPoint..<insertionPoint) }

    /// Whether the selection is an insertion point with nothing selected.
    public var isInsertion: Bool {
        switch indices {
        case .selection(let range): return range.isEmpty
        case .multiSelection(let ranges): return ranges.isEmpty
        }
    }
}

extension TextSelection {
    /// A selection of the UTF-16 range UIKit's text views report, in `text`.
    init(_utf16Range range: NSRange, in text: String) {
        let count = text.utf16.count
        let lower = min(max(range.location, 0), count)
        let upper = min(max(range.location + range.length, lower), count)
        self.init(range: String.Index(utf16Offset: lower, in: text)..<String.Index(utf16Offset: upper, in: text))
    }

    /// The selection as the UTF-16 range UIKit's text views take, or nil when it doesn't fit in `text`. Of several
    /// ranges, the first one.
    func _utf16Range(in text: String) -> NSRange? {
        let range: Range<String.Index>
        switch indices {
        case .selection(let one): range = one
        case .multiSelection(let ranges):
            guard let first = ranges.ranges.first else { return nil }
            range = first
        }
        guard range.upperBound <= text.endIndex else { return nil }
        let lower = range.lowerBound.utf16Offset(in: text)
        return NSRange(location: lower, length: range.upperBound.utf16Offset(in: text) - lower)
    }
}

// MARK: Effects and accessibility values

/// How a palette shows the selected item.
public struct PaletteSelectionEffect: Equatable, Sendable {
    let variant: SymbolVariants?
    let isCustom: Bool
    public static let automatic = PaletteSelectionEffect(variant: nil, isCustom: false)
    public static func symbolVariant(_ variant: SymbolVariants) -> PaletteSelectionEffect {
        PaletteSelectionEffect(variant: variant, isCustom: false)
    }
    public static let custom = PaletteSelectionEffect(variant: nil, isCustom: true)
}

/// How a symbol shows its variable value.
public struct SymbolVariableValueMode: Equatable, Sendable {
    let kind: Int
    public static let color = SymbolVariableValueMode(kind: 0)
    public static let draw = SymbolVariableValueMode(kind: 1)
}

/// Assistive technologies: on Android, `voiceOver` stands for TalkBack and `switchControl` for Switch Access.
public struct AccessibilityTechnologies: SetAlgebra, Sendable {
    var raw: Int

    public static let voiceOver = AccessibilityTechnologies(raw: 1)
    public static let switchControl = AccessibilityTechnologies(raw: 2)

    init(raw: Int) { self.raw = raw }
    public init() { raw = 0 }

    public func contains(_ member: AccessibilityTechnologies) -> Bool { raw & member.raw == member.raw }
    public func union(_ other: AccessibilityTechnologies) -> AccessibilityTechnologies { AccessibilityTechnologies(raw: raw | other.raw) }
    public func intersection(_ other: AccessibilityTechnologies) -> AccessibilityTechnologies { AccessibilityTechnologies(raw: raw & other.raw) }
    public func symmetricDifference(_ other: AccessibilityTechnologies) -> AccessibilityTechnologies {
        AccessibilityTechnologies(raw: raw ^ other.raw)
    }

    @discardableResult
    public mutating func insert(_ newMember: AccessibilityTechnologies) -> (inserted: Bool, memberAfterInsert: AccessibilityTechnologies) {
        let had = contains(newMember)
        raw |= newMember.raw
        return (!had, newMember)
    }

    @discardableResult
    public mutating func remove(_ member: AccessibilityTechnologies) -> AccessibilityTechnologies? {
        let had = intersection(member)
        raw &= ~member.raw
        return had.raw == 0 ? nil : had
    }

    @discardableResult
    public mutating func update(with newMember: AccessibilityTechnologies) -> AccessibilityTechnologies? {
        let had = intersection(newMember)
        raw |= newMember.raw
        return had.raw == 0 ? nil : had
    }

    public mutating func formUnion(_ other: AccessibilityTechnologies) { raw |= other.raw }
    public mutating func formIntersection(_ other: AccessibilityTechnologies) { raw &= other.raw }
    public mutating func formSymmetricDifference(_ other: AccessibilityTechnologies) { raw ^= other.raw }

    public static func == (lhs: AccessibilityTechnologies, rhs: AccessibilityTechnologies) -> Bool { lhs.raw == rhs.raw }
}

/// How a view with direct touch handles touches while a screen reader runs.
public struct AccessibilityDirectTouchOptions: OptionSet, Sendable {
    public let rawValue: UInt
    public init(rawValue: UInt) { self.rawValue = rawValue }
    public static let silentOnTouch = AccessibilityDirectTouchOptions(rawValue: 1)
    public static let requiresActivation = AccessibilityDirectTouchOptions(rawValue: 2)
}

/// Which half of a label and content pair a view is.
public enum AccessibilityLabeledPairRole: Hashable, Sendable {
    case label
    case content
}

extension Text {
    /// How lines of text are aligned: by the layout direction, or by each paragraph's writing direction.
    public struct AlignmentStrategy: Hashable, Sendable {
        let kind: Int
        public static let layoutBased = AlignmentStrategy(kind: 0)
        public static let writingDirectionBased = AlignmentStrategy(kind: 1)
        public static let `default` = AlignmentStrategy(kind: 0)
    }

    /// Where text's writing direction comes from: the layout, or the text's content.
    public struct WritingDirectionStrategy: Hashable, Sendable {
        let kind: Int
        public static let layoutBased = WritingDirectionStrategy(kind: 0)
        public static let contentBased = WritingDirectionStrategy(kind: 1)
        public static let `default` = WritingDirectionStrategy(kind: 0)
    }
}

extension Image {
    /// How much of a display's brightness range an image may use.
    public struct DynamicRange: Hashable, Sendable {
        let kind: Int
        public static let standard = DynamicRange(kind: 0)
        public static let constrainedHigh = DynamicRange(kind: 1)
        public static let high = DynamicRange(kind: 2)
    }
}

// MARK: Keyboard

extension KeyEquivalent: Hashable {
    public typealias ExtendedGraphemeClusterLiteralType = Character
    public typealias UnicodeScalarLiteralType = Character

    public static func == (a: KeyEquivalent, b: KeyEquivalent) -> Bool { a.character == b.character }
    public func hash(into hasher: inout Hasher) { hasher.combine(character) }

    public static let upArrow = KeyEquivalent("\u{F700}")
    public static let downArrow = KeyEquivalent("\u{F701}")
    public static let leftArrow = KeyEquivalent("\u{F702}")
    public static let rightArrow = KeyEquivalent("\u{F703}")
    public static let delete = KeyEquivalent("\u{8}")
    public static let deleteForward = KeyEquivalent("\u{F728}")
    public static let home = KeyEquivalent("\u{F729}")
    public static let end = KeyEquivalent("\u{F72B}")
    public static let pageUp = KeyEquivalent("\u{F72C}")
    public static let pageDown = KeyEquivalent("\u{F72D}")
    public static let clear = KeyEquivalent("\u{F739}")
}

extension KeyboardShortcut: Hashable {
    /// How a shortcut adapts to the keyboard layout and the layout direction.
    public struct Localization: Sendable {
        let kind: Int
        public static let automatic = Localization(kind: 0)
        public static let withoutMirroring = Localization(kind: 1)
        public static let custom = Localization(kind: 2)
    }

    public init(_ key: KeyEquivalent, modifiers: EventModifiers = .command, localization: KeyboardShortcut.Localization) {
        self.init(key, modifiers: modifiers)
        self.localization = localization
    }

    public static func == (lhs: KeyboardShortcut, rhs: KeyboardShortcut) -> Bool {
        lhs.key == rhs.key && lhs.modifiers == rhs.modifiers
    }

    public func hash(into hasher: inout Hasher) {
        hasher.combine(key)
        hasher.combine(modifiers.rawValue)
    }
}
