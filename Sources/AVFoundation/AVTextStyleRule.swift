import Foundation

/// Text styling for legible media (a player item's `textStyleRules`): markup attributes, and which text they
/// apply to (nil: all of it).
open class AVTextStyleRule: NSObject, NSCopying {
    public let textMarkupAttributes: [String: Any]
    public let textSelector: String?

    public init?(textMarkupAttributes: [String: Any] = [:], textSelector: String?) {
        self.textMarkupAttributes = textMarkupAttributes
        self.textSelector = textSelector
        super.init()
    }

    public convenience init?(textMarkupAttributes: [String: Any] = [:]) {
        self.init(textMarkupAttributes: textMarkupAttributes, textSelector: nil)
    }

    private static let attributesKey = "TextMarkupAttributes", selectorKey = "TextSelector"

    /// The rules as property-list dictionaries, for saving.
    open class func propertyList(for textStyleRules: [AVTextStyleRule]) -> Any {
        textStyleRules.map { rule -> [String: Any] in
            var entry: [String: Any] = [attributesKey: rule.textMarkupAttributes]
            if let selector = rule.textSelector { entry[selectorKey] = selector }
            return entry
        }
    }

    /// Rules from `propertyList(for:)`'s output; nil when it isn't one.
    open class func textStyleRules(fromPropertyList plist: Any) -> [AVTextStyleRule]? {
        guard let entries = plist as? [[String: Any]] else { return nil }
        var rules: [AVTextStyleRule] = []
        for entry in entries {
            guard let attributes = entry[attributesKey] as? [String: Any],
                  let rule = AVTextStyleRule(textMarkupAttributes: attributes, textSelector: entry[selectorKey] as? String) else { return nil }
            rules.append(rule)
        }
        return rules
    }

    open func copy(with zone: NSZone? = nil) -> Any {
        AVTextStyleRule(textMarkupAttributes: textMarkupAttributes, textSelector: textSelector)!
    }

    open override func isEqual(_ object: Any?) -> Bool {
        guard let other = object as? AVTextStyleRule else { return false }
        return other.textSelector == textSelector && NSDictionary(dictionary: other.textMarkupAttributes).isEqual(to: textMarkupAttributes)
    }

    open override var hash: Int { textSelector?.hashValue ?? 0 ^ textMarkupAttributes.count }
}
