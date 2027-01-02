import CoreGraphics
import Foundation

// Core Text's attributes for Swift's `AttributedString`: a paragraph's alignment and line height.

extension AttributedString {
    /// How a paragraph's lines line up.
    public enum TextAlignment: Hashable, CaseIterable, Codable, Sendable {
        case left
        case center
        case right
    }

    /// How tall a paragraph's lines are.
    public struct LineHeight: Hashable, Codable, Sendable {
        enum Kind: Hashable, Codable, Sendable {
            case variable, normal, tight, loose
            case multiple(CGFloat)
            case leading(CGFloat)
            case exact(CGFloat)
        }

        let kind: Kind

        /// Each line as tall as its own content.
        public static var variable: AttributedString.LineHeight { LineHeight(kind: .variable) }
        /// The font's own line height.
        public static var normal: AttributedString.LineHeight { LineHeight(kind: .normal) }
        public static var tight: AttributedString.LineHeight { LineHeight(kind: .tight) }
        public static var loose: AttributedString.LineHeight { LineHeight(kind: .loose) }
        /// The font's line height times `factor`.
        public static func multiple(factor: CGFloat) -> AttributedString.LineHeight { LineHeight(kind: .multiple(factor)) }
        /// The font's line height plus `increase` points.
        public static func leading(increase: CGFloat) -> AttributedString.LineHeight { LineHeight(kind: .leading(increase)) }
        /// Exactly `points` tall.
        public static func exact(points: CGFloat) -> AttributedString.LineHeight { LineHeight(kind: .exact(points)) }
    }
}

extension AttributeScopes {
    /// The namespace of Core Text's attribute keys.
    public struct CoreTextAttributes {
        /// A paragraph's alignment.
        @frozen public enum TextAlignmentAttribute: CodableAttributedStringKey {
            public typealias Value = AttributedString.TextAlignment
            public static let name: String = "CoreText.TextAlignment"
            public static let runBoundaries: AttributedString.AttributeRunBoundaries? = .paragraph
        }

        /// A paragraph's line height.
        @frozen public enum LineHeightAttribute: AttributedStringKey {
            public typealias Value = AttributedString.LineHeight
            public static let name: String = "CoreText.LineHeight"
            public static let runBoundaries: AttributedString.AttributeRunBoundaries? = .paragraph
        }
    }
}
