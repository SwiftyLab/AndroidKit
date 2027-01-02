import Foundation
import CoreGraphics
import QuartzCore
import UIKitFoundationShims
import FoundationNetworking
import CoreImage
import CoreData
import CoreLocation
import CoreText
import LinkPresentation
import UniformTypeIdentifiers
import UserNotifications
import Symbols
import DeveloperToolsSupport

// Sections for an indexed table: the current language's alphabet plus "#", and which section a string falls
// in. Without ObjC, a collation string selector can't be looked up by name: the selector forms use the object
// itself when it's a string (or `description` for "description"), else its `description`. The key path and
// closure forms (`section(for:by:)`, `sortedArray(from:by:)`) name the string directly.

@preconcurrency @MainActor open class UILocalizedIndexedCollation: NSObject {
    /// The section titles, the alphabet's letters then "#".
    private var titles: [String]
    private var locale: Locale

    /// The collation for the app's language; `current()` is the usual way to get one.
    public required override init() {
        locale = Locale(identifier: Locale.preferredLanguages.first ?? "en")
        titles = Self.alphabet(for: locale) + ["#"]
        super.init()
    }

    /// Collates for another language (tests).
    func _use(_ locale: Locale) {
        self.locale = locale
        titles = Self.alphabet(for: locale) + ["#"]
    }

    /// The collation for the app's language.
    @discardableResult open class func current() -> Self { Self() }

    open var sectionTitles: [String] { titles }

    /// The index's titles, the same as `sectionTitles` (iOS adds no extra entries for these alphabets).
    open var sectionIndexTitles: [String] { titles }

    @discardableResult open func section(forSectionIndexTitle indexTitleIndex: Int) -> Int {
        max(0, min(indexTitleIndex, titles.count - 1))
    }

    @discardableResult open func section(for object: Any, collationStringSelector selector: Selector) -> Int {
        section(forString: Self.string(of: object, selector: selector))
    }

    @discardableResult open func sortedArray(from array: [Any], collationStringSelector selector: Selector) -> [Any] {
        sorted(array) { Self.string(of: $0, selector: selector) }
    }

    /// The section for an object's collation string, named by a key path.
    public func section<T>(for object: T, by keyPath: KeyPath<T, String>) -> Int {
        section(forString: object[keyPath: keyPath])
    }

    /// The section for an object's collation string, given by a closure.
    public func section<T>(for object: T, by collationString: (T) -> String) -> Int {
        section(forString: collationString(object))
    }

    /// Objects sorted by their collation strings, named by a key path.
    public func sortedArray<T>(from array: [T], by keyPath: KeyPath<T, String>) -> [T] {
        sorted(array) { $0[keyPath: keyPath] }
    }

    /// Objects sorted by their collation strings, given by a closure.
    public func sortedArray<T>(from array: [T], by collationString: (T) -> String) -> [T] {
        sorted(array, collationString)
    }

    // MARK: Collating

    func section(forString string: String) -> Int {
        guard let first = string.trimmingCharacters(in: .whitespacesAndNewlines).first else { return titles.count - 1 }
        if let i = titles.dropLast().firstIndex(of: String(first).uppercased()) { return i }
        let letter = String(first).folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: locale).uppercased()
        if let i = titles.dropLast().firstIndex(of: letter) { return i }
        // A letter of another script (a Chinese name in an English index) goes under "#", as on iOS.
        guard first.isLetter, let title = titles.first?.unicodeScalars.first, let scalar = first.unicodeScalars.first,
              Self.script(of: scalar) == Self.script(of: title) else { return titles.count - 1 }
        // A letter of the alphabet's script but not in it (Ł in English) goes under the last title it sorts after.
        var section = titles.count - 1
        for (i, title) in titles.dropLast().enumerated() where title.compare(letter, options: [.caseInsensitive, .diacriticInsensitive], range: nil, locale: locale) != .orderedDescending {
            section = i
        }
        return section
    }

    private func sorted<T>(_ array: [T], _ key: (T) -> String) -> [T] {
        let keyed = array.enumerated().map { (offset: $0.offset, key: key($0.element), element: $0.element) }
        return keyed.sorted { a, b in
            switch a.key.compare(b.key, options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], range: nil, locale: locale) {
            case .orderedAscending: true
            case .orderedDescending: false
            case .orderedSame: a.offset < b.offset
            }
        }.map(\.element)
    }

    static func string(of object: Any, selector: Selector) -> String {
        if let s = object as? String { return s }
        if let s = object as? NSString { return s as String }
        if let s = object as? CustomStringConvertible { return s.description }
        return String(describing: object)
    }

    private enum Script { case latin, greek, cyrillic, other }

    /// The script of a letter, as far as the alphabets here need.
    private static func script(of scalar: Unicode.Scalar) -> Script {
        switch scalar.value {
        case 0x41...0x5A, 0x61...0x7A, 0xC0...0x24F, 0x1E00...0x1EFF, 0xFF21...0xFF3A, 0xFF41...0xFF5A: .latin
        case 0x370...0x3FF, 0x1F00...0x1FFF: .greek
        case 0x400...0x52F: .cyrillic
        default: .other
        }
    }

    /// The letters a language's index shows.
    static func alphabet(for locale: Locale) -> [String] {
        let latin = (UnicodeScalar("A").value...UnicodeScalar("Z").value).compactMap { UnicodeScalar($0).map { String($0) } }
        switch locale.language.languageCode?.identifier ?? "en" {
        case "ru", "uk", "be", "bg", "sr", "mk":
            return "АБВГДЕЖЗИЙКЛМНОПРСТУФХЦЧШЩЫЭЮЯ".map(String.init)
        case "el":
            return "ΑΒΓΔΕΖΗΘΙΚΛΜΝΞΟΠΡΣΤΥΦΧΨΩ".map(String.init)
        case "sv", "fi":
            return latin + ["Å", "Ä", "Ö"]
        case "da", "nb", "nn", "no":
            return latin + ["Æ", "Ø", "Å"]
        default:
            return latin
        }
    }

    // MARK: @generated stubs begin UILocalizedIndexedCollation
    // MARK: @generated stubs end
}
