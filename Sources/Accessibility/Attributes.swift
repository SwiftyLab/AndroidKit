// The accessibility attributes of `AttributedString` (`accessibilitySpeechSpellsOutCharacters`,
// `accessibilityHeadingLevel`, …), with their names as `NSAttributedString` keys and in Markdown
// (`^[text](accessibilitySpeechSpellsOutCharacters: true)`). They're kept with the text; TalkBack reads text as plain
// strings, so it doesn't follow them (see docs/frameworks/system-frameworks.md).
import Foundation

extension NSAttributedString.Key {
    /// A range's speech, as an SSML fragment.
    public static let AXSpeechAttributeSSML = NSAttributedString.Key("AXSpeechAttributeSSML")
}

extension AttributeScopes {
    public var accessibility: AttributeScopes.AccessibilityAttributes.Type { AttributeScopes.AccessibilityAttributes.self }

    /// The accessibility attributes.
    public struct AccessibilityAttributes: AttributeScope {
        public let accessibilityHeadingLevel: AttributeScopes.AccessibilityAttributes.HeadingLevelAttribute
        public let accessibilityTextCustom: AttributeScopes.AccessibilityAttributes.TextCustomAttribute
        public let accessibilityTextualContext: AttributeScopes.AccessibilityAttributes.TextualContextAttribute
        public let accessibilitySpeechIncludesPunctuation: AttributeScopes.AccessibilityAttributes.IncludesPunctuationAttribute
        public let accessibilitySpeechAdjustedPitch: AttributeScopes.AccessibilityAttributes.AdjustedPitchAttribute
        public let accessibilitySpeechSpellsOutCharacters: AttributeScopes.AccessibilityAttributes.SpellOutAttribute
        @available(*, deprecated, renamed: "accessibilitySpeechAnnouncementPriority")
        public let accessibilitySpeechAnnouncementsQueued: AttributeScopes.AccessibilityAttributes.QueueAnnouncementAttribute
        public let accessibilitySpeechPhoneticNotation: AttributeScopes.AccessibilityAttributes.IPANotationAttribute
        public let accessibilitySpeechAnnouncementPriority: AttributeScopes.AccessibilityAttributes.AnnouncementPriorityAttribute
        public let accessibilitySpeechSSML: AttributeScopes.AccessibilityAttributes.SpeechSSMLAttribute

        public typealias DecodingConfiguration = AttributeScopeCodableConfiguration
        public typealias EncodingConfiguration = AttributeScopeCodableConfiguration
    }
}

extension AttributeDynamicLookup {
    public subscript<T: AttributedStringKey>(dynamicMember keyPath: KeyPath<AttributeScopes.AccessibilityAttributes, T>) -> T {
        self[T.self]
    }
}

/// The error a conversion from an `NSAttributedString` value throws when the value isn't one the attribute takes.
struct _AccessibilityAttributeValueError: Error {}

extension AttributeScopes.AccessibilityAttributes {
    /// A heading's level.
    @frozen public enum HeadingLevelAttribute: CodableAttributedStringKey, MarkdownDecodableAttributedStringKey, Sendable {
        public typealias Value = AttributeScopes.AccessibilityAttributes.HeadingLevelAttribute.HeadingLevel
        public typealias ObjectiveCValue = NSNumber
        public static var name: String { "UIAccessibilitySpeechAttributeHeadingLevel" }
        public static let markdownName = "accessibilityHeadingLevel"

        public static func decodeMarkdown(from decoder: any Decoder) throws -> AttributeScopes.AccessibilityAttributes.HeadingLevelAttribute.HeadingLevel {
            let container = try decoder.singleValueContainer()
            if let level = try? container.decode(Int.self), let value = HeadingLevel(rawValue: level) { return value }
            let text = try container.decode(String.self)
            guard let value = HeadingLevel(rawValue: Int(text.drop(while: { $0 == "h" })) ?? -1) else {
                throw DecodingError.dataCorruptedError(in: container, debugDescription: "Not a heading level: \(text)")
            }
            return value
        }

        public static func objectiveCValue(for value: AttributeScopes.AccessibilityAttributes.HeadingLevelAttribute.HeadingLevel) throws -> NSNumber {
            NSNumber(value: value.rawValue)
        }

        public static func value(for object: NSNumber) throws -> AttributeScopes.AccessibilityAttributes.HeadingLevelAttribute.HeadingLevel {
            guard let value = HeadingLevel(rawValue: object.intValue) else { throw _AccessibilityAttributeValueError() }
            return value
        }

        public enum HeadingLevel: Int, Codable, Sendable {
            case unspecified, h1, h2, h3, h4, h5, h6
        }
    }

    /// Custom words for how a range is read, such as names of parts of a formula.
    @frozen public enum TextCustomAttribute: CodableAttributedStringKey, MarkdownDecodableAttributedStringKey, Sendable {
        public typealias Value = [String]
        public static var name: String { "UIAccessibilityTextAttributeCustom" }
        public static let markdownName = "accessibilityTextCustom"
    }

    /// The kind of text a range is, such as source code or a spreadsheet.
    @frozen public enum TextualContextAttribute: CodableAttributedStringKey, MarkdownDecodableAttributedStringKey, Sendable {
        public typealias Value = AttributeScopes.AccessibilityAttributes.TextualContextAttribute.TextualContext
        public typealias ObjectiveCValue = NSString
        public static var name: String { "UIAccessibilityTextAttributeContext" }
        public static let markdownName = "accessibilityTextualContext"

        public static func decodeMarkdown(from decoder: any Decoder) throws -> AttributeScopes.AccessibilityAttributes.TextualContextAttribute.TextualContext {
            try TextualContext(from: decoder)
        }

        public static func objectiveCValue(for value: AttributeScopes.AccessibilityAttributes.TextualContextAttribute.TextualContext) throws -> NSString {
            NSString(string: value.rawValue)
        }

        public static func value(for object: NSString) throws -> AttributeScopes.AccessibilityAttributes.TextualContextAttribute.TextualContext {
            guard let value = TextualContext(rawValue: String(describing: object)) else { throw _AccessibilityAttributeValueError() }
            return value
        }

        public enum TextualContext: String, Codable, Sendable {
            case plain
            case console
            case fileSystem
            case messaging
            case narrative
            case sourceCode
            case spreadsheet
            case wordProcessing
        }
    }

    /// Whether punctuation in a range is spoken.
    @frozen public enum IncludesPunctuationAttribute: CodableAttributedStringKey, MarkdownDecodableAttributedStringKey, Sendable {
        public typealias Value = Bool
        public static var name: String { "UIAccessibilitySpeechAttributePunctuation" }
        public static let markdownName = "accessibilitySpeechPunctuation"
    }

    /// The pitch a range is spoken at, 0 to 2 (1 is normal).
    @frozen public enum AdjustedPitchAttribute: CodableAttributedStringKey, MarkdownDecodableAttributedStringKey, Sendable {
        public typealias Value = Double
        public typealias ObjectiveCValue = NSNumber
        public static var name: String { "UIAccessibilitySpeechAttributePitch" }
        public static let markdownName = "accessibilitySpeechAdjustedPitch"

        public static func objectiveCValue(for value: Double) throws -> NSNumber { NSNumber(value: value) }
        public static func value(for object: NSNumber) throws -> Double { object.doubleValue }
    }

    /// Whether a range is spelled out letter by letter.
    @frozen public enum SpellOutAttribute: CodableAttributedStringKey, MarkdownDecodableAttributedStringKey, Sendable {
        public typealias Value = Bool
        public static var name: String { "UIAccessibilitySpeechAttributeSpellOut" }
        public static let markdownName = "accessibilitySpeechSpellsOutCharacters"
    }

    /// Whether an announcement waits for the one being spoken.
    @available(*, deprecated, renamed: "AnnouncementPriorityAttribute")
    @frozen public enum QueueAnnouncementAttribute: CodableAttributedStringKey, MarkdownDecodableAttributedStringKey, Sendable {
        public typealias Value = Bool
        public static var name: String { "UIAccessibilitySpeechAttributeQueueAnnouncement" }
        public static let markdownName = "accessibilitySpeechQueueAnnouncement"
    }

    /// How a range is pronounced, in the International Phonetic Alphabet.
    @frozen public enum IPANotationAttribute: CodableAttributedStringKey, MarkdownDecodableAttributedStringKey, Sendable {
        public typealias Value = String
        public static var name: String { "UIAccessibilitySpeechAttributeIPANotation" }
        public static let markdownName = "accessibilitySpeechPhoneticNotation"
    }

    /// Whether an announcement interrupts the one being spoken.
    @frozen public enum AnnouncementPriorityAttribute: CodableAttributedStringKey, MarkdownDecodableAttributedStringKey, Sendable {
        public typealias Value = AttributeScopes.AccessibilityAttributes.AnnouncementPriorityAttribute.AnnouncementPriority
        public typealias ObjectiveCValue = NSString
        public static var name: String { "UIAccessibilitySpeechAttributeAnnouncementPriority" }
        public static let markdownName = "accessibilitySpeechAnnouncementPriority"

        public static func objectiveCValue(for value: AttributeScopes.AccessibilityAttributes.AnnouncementPriorityAttribute.AnnouncementPriority) throws -> NSString {
            NSString(string: value.rawValue)
        }

        public static func value(for object: NSString) throws -> AttributeScopes.AccessibilityAttributes.AnnouncementPriorityAttribute.AnnouncementPriority {
            guard let value = AnnouncementPriority(rawValue: String(describing: object)) else { throw _AccessibilityAttributeValueError() }
            return value
        }

        public enum AnnouncementPriority: String, Codable, Sendable {
            case low
            case `default`
            case high
        }
    }

    /// How a range is spoken, as an SSML fragment.
    @frozen public enum SpeechSSMLAttribute: CodableAttributedStringKey, MarkdownDecodableAttributedStringKey, Sendable {
        public typealias Value = String
        public static var name: String { NSAttributedString.Key.AXSpeechAttributeSSML.rawValue }
        public static let markdownName = "accessibilitySpeechSSML"
    }
}
