import Foundation
import UIKitFoundationShims

// Converting between `AttributedString` and `NSAttributedString`, which swift-corelibs-foundation lacks. As on
// iOS, an attribute crosses over when the scope has a key of its name: UIKit's (font, colors, paragraph style,
// kern, tracking, baseline offset, underline, strikethrough, shadow) and Foundation's link and inline
// presentation intent. Others are dropped.

extension AttributedString {
    /// `nsStr`'s text and its UIKit and Foundation attributes.
    public init(_ nsStr: NSAttributedString) {
        self.init(_bridging: nsStr)
    }

    /// `nsStr`'s text and the attributes `scope` has. AndroidKit converts UIKit's and Foundation's attributes
    /// whichever scope is given, and doesn't throw.
    public init<S: AttributeScope>(_ nsStr: NSAttributedString, including scope: KeyPath<AttributeScopes, S.Type>) throws {
        self.init(_bridging: nsStr)
    }

    public init<S: AttributeScope>(_ nsStr: NSAttributedString, including scope: S.Type) throws {
        self.init(_bridging: nsStr)
    }

    private init(_bridging nsStr: NSAttributedString) {
        var result = AttributedString()
        let whole = NSRange(location: 0, length: nsStr.length)
        nsStr.enumerateAttributes(in: whole, options: []) { attributes, range, _ in
            let text = (nsStr.string as NSString).substring(with: range)
            var container = _UIKitAttributedText.container(attributes)
            if let link = attributes[.link] {
                if let url = link as? URL { container.link = url }
                else if let string = link as? String, let url = URL(string: string) { container.link = url }
            }
            if let intent = _AttributedStringBridging.intent(attributes[_AttributedStringBridging.inlinePresentationIntentKey]) {
                container.inlinePresentationIntent = intent
            }
            result.append(AttributedString(text, attributes: container))
        }
        self = result
    }
}

extension NSAttributedString {
    /// `attrStr`'s text and its UIKit and Foundation attributes.
    public convenience init(_ attrStr: AttributedString) {
        self.init(attributedString: _AttributedStringBridging.nsAttributedString(attrStr))
    }

    /// `attrStr`'s text and the attributes `scope` has. AndroidKit converts UIKit's and Foundation's attributes
    /// whichever scope is given, and doesn't throw.
    public convenience init<S: AttributeScope>(_ attrStr: AttributedString, including scope: KeyPath<AttributeScopes, S.Type>) throws {
        self.init(attrStr)
    }

    public convenience init<S: AttributeScope>(_ attrStr: AttributedString, including scope: S.Type) throws {
        self.init(attrStr)
    }
}

enum _AttributedStringBridging {
    /// Foundation's name for the inline presentation intent attribute.
    static let inlinePresentationIntentKey = NSAttributedString.Key(
        rawValue: AttributeScopes.FoundationAttributes.InlinePresentationIntentAttribute.name)

    static func intent(_ value: Any?) -> InlinePresentationIntent? {
        if let intent = value as? InlinePresentationIntent { return intent }
        if let raw = value as? UInt { return InlinePresentationIntent(rawValue: raw) }
        if let raw = value as? Int, raw >= 0 { return InlinePresentationIntent(rawValue: UInt(raw)) }
        if let raw = value as? NSNumber { return InlinePresentationIntent(rawValue: raw.uintValue) }
        return nil
    }

    static func nsAttributedString(_ text: AttributedString) -> NSAttributedString {
        let result = NSMutableAttributedString(string: "")
        for run in text.runs {
            var attributes = _UIKitAttributedText.attributes(run.attributes)
            if let link = run.link { attributes[.link] = link }
            if let intent = run.inlinePresentationIntent { attributes[inlinePresentationIntentKey] = intent.rawValue }
            result.append(NSAttributedString(string: String(text.characters[run.range]), attributes: attributes))
        }
        return result
    }
}
