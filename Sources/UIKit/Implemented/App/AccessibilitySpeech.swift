import Foundation
import UIKitFoundationShims

// What attributed accessibility strings carry for speech, as far as TalkBack can use it: text marked
// `.accessibilitySpeechSpellOut` is spelled out letter by letter, and `.accessibilitySpeechLanguage` picks
// the element's language when `accessibilityLanguage` doesn't. Pitch, punctuation, IPA notation and
// announcement priority have no counterpart in the text TalkBack reads, so they're dropped.

extension UIResponder {
    /// The attributed string set for `key`, while it still matches the plain property; else the plain text.
    func _axAttributed(_ key: String, _ plain: String?) -> NSAttributedString? {
        if let block = _axStorage?.values[key + "Block"] as? () -> NSAttributedString? { return block() }
        if let stored = _axStorage?.values[key] as? NSAttributedString, stored.string == plain { return stored }
        return plain.map { NSAttributedString(string: $0) }
    }

    /// The label as TalkBack should read it: spelled-out ranges become letters separated by spaces.
    var _axSpokenLabel: String? {
        guard let attributed = _axStorage?.values["attributedLabel"] as? NSAttributedString,
              attributed.string == accessibilityLabel else { return accessibilityLabel }
        return Self._spoken(attributed)
    }

    /// The language of an attributed label (`.accessibilitySpeechLanguage`).
    var _axSpeechLanguage: String? {
        guard let attributed = _axStorage?.values["attributedLabel"] as? NSAttributedString, attributed.length > 0,
              attributed.string == accessibilityLabel else { return nil }
        return attributed._runs.lazy.compactMap { $0.attributes[.accessibilitySpeechLanguage] as? String }.first
    }

    static func _spoken(_ attributed: NSAttributedString) -> String {
        var result = ""
        let ns = attributed.string as NSString
        attributed._ownCopy().enumerateAttribute(.accessibilitySpeechSpellOut, in: NSRange(location: 0, length: attributed.length)) { value, range, _ in
            let text = ns.substring(with: range)
            let spell = (value as? Bool) ?? (value as? NSNumber)?.boolValue ?? false
            guard spell else { result += text; return }
            let letters = text.filter { !$0.isWhitespace }.map(String.init).joined(separator: " ")
            if !result.isEmpty, result.last?.isWhitespace == false { result += " " }
            result += letters
        }
        return result
    }
}
