import Foundation

/// Swift spellings of the values Interface Builder saves.
enum SwiftValue {
    /// A Swift string literal.
    static func string(_ s: String) -> String {
        var out = "\""
        for scalar in s.unicodeScalars {
            switch scalar {
            case "\\": out += "\\\\"
            case "\"": out += "\\\""
            case "\n": out += "\\n"
            case "\r": out += "\\r"
            case "\t": out += "\\t"
            case _ where scalar.value < 0x20 || scalar.value == 0x7F:
                out += "\\u{\(String(scalar.value, radix: 16))}"
            default: out.unicodeScalars.append(scalar)
            }
        }
        return out + "\""
    }

    /// A number literal, kept as saved ("16", "0.5", "-8"), or 0 when it isn't one.
    static func number(_ s: String?) -> String {
        guard let s, let d = Double(s), d.isFinite else { return "0" }
        if s.contains("e") || s.contains("E") { return String(d) }
        return s
    }

    /// A Swift identifier for an object id ("WuQ-to-0ui" -> "o_WuQ_to_0ui").
    static func identifier(_ id: String, prefix: String = "o_") -> String {
        prefix + String(id.map { $0.isLetter || $0.isNumber ? $0 : "_" })
    }

    /// A type name from a file name ("Main.storyboard" -> "Main_storyboard").
    static func typeName(_ name: String) -> String {
        var out = String(name.map { $0.isLetter || $0.isNumber ? $0 : "_" })
        if out.first?.isNumber == true { out = "_" + out }
        return out
    }

    /// IB's colon-separated multiplier ("2:1") or plain number.
    static func multiplier(_ s: String?) -> String {
        guard let s else { return "1" }
        let parts = s.split(separator: ":")
        if parts.count == 2, let a = Double(parts[0]), let b = Double(parts[1]), b != 0 { return String(a / b) }
        return number(s)
    }

    static func lowerFirst(_ s: String) -> String { s.prefix(1).lowercased() + s.dropFirst() }
    static func upperFirst(_ s: String) -> String { s.prefix(1).uppercased() + s.dropFirst() }

    // MARK: Enums whose saved names differ from Swift's

    static let lineBreakModes = [
        "wordWrap": "byWordWrapping", "characterWrap": "byCharWrapping", "clip": "byClipping",
        "headTruncation": "byTruncatingHead", "tailTruncation": "byTruncatingTail", "middleTruncation": "byTruncatingMiddle",
    ]
    static let cellStyles = [
        "IBUITableViewCellStyleDefault": "default", "IBUITableViewCellStyleValue1": "value1",
        "IBUITableViewCellStyleValue2": "value2", "IBUITableViewCellStyleSubtitle": "subtitle",
    ]
    static let textStyles = [
        "UICTFontTextStyleBody": "body", "UICTFontTextStyleCallout": "callout", "UICTFontTextStyleCaption1": "caption1",
        "UICTFontTextStyleCaption2": "caption2", "UICTFontTextStyleFootnote": "footnote", "UICTFontTextStyleHeadline": "headline",
        "UICTFontTextStyleSubhead": "subheadline", "UICTFontTextStyleTitle0": "largeTitle", "UICTFontTextStyleTitle1": "title1",
        "UICTFontTextStyleTitle2": "title2", "UICTFontTextStyleTitle3": "title3", "UICTFontTextStyleExtraLargeTitle": "extraLargeTitle",
        "UICTFontTextStyleExtraLargeTitle2": "extraLargeTitle2",
    ]
    static let activityStyles = ["white": "white", "whiteLarge": "whiteLarge", "gray": "gray", "medium": "medium", "large": "large"]
    static let separatorStyles = ["none": "none", "default": "singleLine", "singleLine": "singleLine", "singleLineEtched": "singleLine"]
    static let textContentTypes = [
        "one-time-code": "oneTimeCode", "new-password": "newPassword", "tel": "telephoneNumber", "email": "emailAddress",
        "url": "URL", "address-line1": "streetAddressLine1", "address-line2": "streetAddressLine2", "country-name": "countryName",
        "postal-code": "postalCode", "given-name": "givenName", "family-name": "familyName", "name": "name",
        "username": "username", "password": "password", "cc-number": "creditCardNumber", "address-level2": "addressCity",
        "address-level1": "addressState", "organization": "organizationName", "nickname": "nickname", "job-title": "jobTitle",
        "street-address": "fullStreetAddress", "location": "location", "middle-name": "middleName",
        "honorific-prefix": "namePrefix", "honorific-suffix": "nameSuffix",
    ]
    static let layoutAttributes: Set<String> = [
        "left", "right", "top", "bottom", "leading", "trailing", "width", "height", "centerX", "centerY",
        "lastBaseline", "firstBaseline", "leftMargin", "rightMargin", "topMargin", "bottomMargin", "leadingMargin",
        "trailingMargin", "centerXWithinMargins", "centerYWithinMargins",
    ]
    static func layoutAttribute(_ s: String) -> String {
        if s == "baseline" { return "lastBaseline" }
        return layoutAttributes.contains(s) ? s : "notAnAttribute"
    }
    static let presentationStyles: Set<String> = [
        "fullScreen", "pageSheet", "formSheet", "currentContext", "custom", "overFullScreen", "overCurrentContext",
        "popover", "none", "automatic",
    ]
    static let transitionStyles: Set<String> = ["coverVertical", "flipHorizontal", "crossDissolve", "partialCurl"]
    static let systemItems = [
        "done": "done", "cancel": "cancel", "edit": "edit", "save": "save", "add": "add", "flexibleSpace": "flexibleSpace",
        "fixedSpace": "fixedSpace", "compose": "compose", "reply": "reply", "action": "action", "organize": "organize",
        "bookmarks": "bookmarks", "search": "search", "refresh": "refresh", "stop": "stop", "camera": "camera",
        "trash": "trash", "play": "play", "pause": "pause", "rewind": "rewind", "fastForward": "fastForward",
        "undo": "undo", "redo": "redo", "close": "close",
    ]
    static let blurStyles: Set<String> = [
        "extraLight", "light", "dark", "regular", "prominent", "systemUltraThinMaterial", "systemThinMaterial",
        "systemMaterial", "systemThickMaterial", "systemChromeMaterial", "systemUltraThinMaterialLight",
        "systemThinMaterialLight", "systemMaterialLight", "systemThickMaterialLight", "systemChromeMaterialLight",
        "systemUltraThinMaterialDark", "systemThinMaterialDark", "systemMaterialDark", "systemThickMaterialDark",
        "systemChromeMaterialDark",
    ]
    static let accessibilityTraits = [
        "button": "button", "link": "link", "image": "image", "selected": "selected", "playsSound": "playsSound",
        "keyboardKey": "keyboardKey", "staticText": "staticText", "summaryElement": "summaryElement",
        "notEnabled": "notEnabled", "updatesFrequently": "updatesFrequently", "searchField": "searchField",
        "startsMediaSession": "startsMediaSession", "adjustable": "adjustable", "allowsDirectInteraction": "allowsDirectInteraction",
        "causesPageTurn": "causesPageTurn", "header": "header", "tabBar": "tabBar", "toggleButton": "toggleButton",
        "supportsZoom": "supportsZoom",
    ]
}
