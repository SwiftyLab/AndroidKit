import Foundation

// AttributedString API that iOS's Foundation has and Android's lacks: converting between `NSRange` and ranges of an
// `AttributedString` (for moving runs into an `NSAttributedString`), and the `inlinePresentationIntent` attribute.

extension NSRange {
    /// The UTF-16 range of `region` in `target`, as `NSAttributedString` counts it.
    public init<R: RangeExpression, S: AttributedStringProtocol>(_ region: R, in target: S)
    where R.Bound == AttributedString.Index {
        let range = region.relative(to: target.characters)
        let location = target.utf16.distance(from: target.startIndex, to: range.lowerBound)
        let length = target.utf16.distance(from: range.lowerBound, to: range.upperBound)
        self.init(location: location, length: length)
    }
}

extension Range where Bound == AttributedString.Index {
    /// The range of `target` at the UTF-16 range `range`, or `nil` if `range` is `NSNotFound` or reaches past the end.
    public init?<S: AttributedStringProtocol>(_ range: NSRange, in target: S) {
        guard range.location != NSNotFound, range.location >= 0, range.length >= 0,
            range.location + range.length <= target.utf16.count
        else { return nil }
        let lower = target.utf16.index(target.startIndex, offsetBy: range.location)
        let upper = target.utf16.index(lower, offsetBy: range.length)
        self = lower..<upper
    }
}

/// How a run of text is presented inline: emphasis, code and the like, which Markdown's inline markup gives.
public struct InlinePresentationIntent: OptionSet, Hashable, Codable, Sendable {
    public let rawValue: UInt
    public init(rawValue: UInt) { self.rawValue = rawValue }

    // The raw values are iOS's.
    public static let emphasized = InlinePresentationIntent(rawValue: 1 << 0)
    public static let stronglyEmphasized = InlinePresentationIntent(rawValue: 1 << 1)
    public static let code = InlinePresentationIntent(rawValue: 1 << 2)
    public static let strikethrough = InlinePresentationIntent(rawValue: 1 << 5)
    public static let softBreak = InlinePresentationIntent(rawValue: 1 << 6)
    public static let lineBreak = InlinePresentationIntent(rawValue: 1 << 7)
    public static let inlineHTML = InlinePresentationIntent(rawValue: 1 << 8)
    public static let blockHTML = InlinePresentationIntent(rawValue: 1 << 9)
}

extension AttributeScopes.FoundationAttributes {
    /// The key of `inlinePresentationIntent`.
    public struct InlinePresentationIntentAttribute: CodableAttributedStringKey, Sendable {
        public typealias Value = InlinePresentationIntent
        public static let name = "NSInlinePresentationIntent"
    }

    /// How a run is presented inline, e.g. `.stronglyEmphasized` for bold. Set and read through `AttributedString`'s
    /// and its runs' dynamic members, as on iOS: `text.inlinePresentationIntent = .stronglyEmphasized`.
    ///
    /// `AttributedString(markdown:)` sets it (AttributedStringMarkdown.swift).
    public var inlinePresentationIntent: InlinePresentationIntentAttribute { InlinePresentationIntentAttribute() }
}
