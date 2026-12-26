import CoreGraphics
import Foundation
import UIKitPlatform
#if canImport(Glibc)
import Glibc
#elseif canImport(Android)
import Android
#endif

// Themes written as changes to another theme, the format of `assets/AndroidKit/theme.json`:
//
//     {
//         "base": "Material",                 a name for UITheme.named(_:)
//         "name": "Brand",
//         "seed": "#34C759",                  Material in colors made from this one, instead of a base
//         "colors": {
//             "primary": { "light": "#006E1C", "dark": "#7EDB7B" },
//             "separator": "#80808080"        the same in light and dark
//         },
//         "typography": { "headline": { "size": 18, "weight": "bold" } },
//         "shapes": { "medium": 14 },
//         "controls": { "switch": { "size": [56, 32], "onTrack": "tertiary" } },
//         "motion": { "switch": { "stiffness": 800, "damping": 0.6 } }
//     }
//
// Every key is optional. `UITheme.init(from:)` reads it too, so `JSONDecoder` can.

/// A JSON object of changes to a theme or a part of one. What's wrong in it is logged with its key and skipped, and
/// what it would have changed stays as it was.
struct _ThemeChanges {
    private struct Key: CodingKey {
        let stringValue: String
        var intValue: Int? { nil }
        init(stringValue: String) { self.stringValue = stringValue }
        init?(intValue: Int) { nil }
    }
    private let container: KeyedDecodingContainer<Key>

    init(_ decoder: Decoder) throws { container = try decoder.container(keyedBy: Key.self) }
    private init(_ container: KeyedDecodingContainer<Key>) { self.container = container }

    var keys: [String] { container.allKeys.map(\.stringValue).sorted() }
    func contains(_ key: String) -> Bool { container.contains(Key(stringValue: key)) }

    func reject(_ key: String, _ why: String) {
        let path = (container.codingPath.map(\.stringValue) + [key]).joined(separator: ".")
        UITheme._logError("\(path) \(why)")
    }

    /// Logs the keys that aren't among `known`.
    func rejectKeys(except known: [String]) {
        for key in keys where !known.contains(key) { reject(key, "isn't a key of themes: use \(known.joined(separator: ", "))") }
    }

    func value<T: Decodable>(_ key: String, _ type: T.Type = T.self, expected: String) -> T? {
        guard contains(key) else { return nil }
        if let value = try? container.decode(type, forKey: Key(stringValue: key)) { return value }
        reject(key, "isn't \(expected)")
        return nil
    }

    func object(_ key: String) -> _ThemeChanges? {
        guard contains(key) else { return nil }
        if let nested = try? container.nestedContainer(keyedBy: Key.self, forKey: Key(stringValue: key)) { return _ThemeChanges(nested) }
        reject(key, "isn't an object")
        return nil
    }

    func isString(_ key: String) -> Bool { (try? container.decode(String.self, forKey: Key(stringValue: key))) != nil }

    /// A color in one appearance: "#RRGGBB", "#RRGGBBAA", or as `UITheme.Color` encodes it.
    func color(_ key: String) -> UITheme.Color.Components? {
        guard contains(key) else { return nil }
        let codingKey = Key(stringValue: key)
        if let components = try? container.decode(UITheme.Color.Components.self, forKey: codingKey) { return components }
        if let hex = try? container.decode(String.self, forKey: codingKey), let components = UITheme.Color.Components(hex: hex) { return components }
        reject(key, "isn't a color like \"#RRGGBB\" or \"#RRGGBBAA\"")
        return nil
    }

    func change<Part: _ThemePart>(_ part: inout Part, _ key: String) {
        if let changes = object(key) { part.apply(changes) }
    }
}

/// A part of a theme that a theme file can change, under a key of its own.
protocol _ThemePart {
    mutating func apply(_ changes: _ThemeChanges)
}

extension UITheme {
    /// No theme has the name a theme file gives as its base.
    struct _UnknownBase: Error, CustomStringConvertible {
        let name: String
        var description: String { "there's no theme named \"\(name)\"" }
    }

    init(_ changes: _ThemeChanges) throws {
        let baseName = changes.value("base", String.self, expected: "a theme's name")
        var theme = UITheme._default
        if let baseName {
            guard let base = UITheme.named(baseName) else { throw _UnknownBase(name: baseName) }
            theme = base
        } else if changes.contains("seed") {
            theme = .material
        }
        if let seed = changes.color("seed") {
            if let baseName, baseName.lowercased() != UITheme.material.name.lowercased() {
                changes.reject("seed", "needs the base \"Material\", not \"\(baseName)\"")
            } else {
                theme = .material(seed: seed.color(isDark: false))
            }
        }
        var values = theme._values
        values.apply(changes)
        self.init(values)
    }

    /// A whole theme as `encode(to:)` writes it, or else changes to another theme. Decoding one directly asks for a
    /// `base` or `seed`, so that a whole theme with something missing is an error.
    init(from decoder: Decoder, needsBase: Bool) throws {
        do {
            let values = try Values(from: decoder)
            guard UITheme._hasSafeNumbers(values.shapes), UITheme._hasSafeNumbers(values.controls),
                  UITheme._hasSafeNumbers(values.motion) else {
                throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "A size of controls is from 0 to 1000, and an opacity from 0 to 1"))
            }
            self.init(values)
        } catch {
            guard let changes = try? _ThemeChanges(decoder), !needsBase || changes.contains("base") || changes.contains("seed") else { throw error }
            try self.init(changes)
        }
    }

    static func _logError(_ message: String) { Platforms.current?.log(.error, "UIKit: theme: \(message)") }
}

extension UITheme.Values: _ThemePart {
    mutating func apply(_ changes: _ThemeChanges) {
        changes.rejectKeys(except: ["base", "name", "seed", "colors", "typography", "shapes", "controls", "motion"])
        if let name = changes.value("name", String.self, expected: "a string") { self.name = name }
        changes.change(&colors, "colors")
        changes.change(&typography, "typography")
        changes.change(&shapes, "shapes")
        changes.change(&controls, "controls")
        changes.change(&motion, "motion")
    }
}

extension UITheme.Colors: _ThemePart {
    mutating func apply(_ changes: _ThemeChanges) {
        self = _withEach { colors in
            for key in changes.keys {
                guard colors[key] != nil else {
                    changes.reject(key, "isn't a color of themes")
                    continue
                }
                colors[key]?.apply(changes, key)
            }
        }
    }
}

extension UITheme.Color {
    /// One string for both appearances, or an object with a string for each.
    mutating func apply(_ changes: _ThemeChanges, _ key: String) {
        if changes.isString(key) {
            if let color = changes.color(key) { self = UITheme.Color(light: color, dark: color) }
            return
        }
        guard let changes = changes.object(key) else { return }
        changes.rejectKeys(except: ["light", "dark", "elevatedDark"])
        if let light = changes.color("light") { self.light = light }
        if let dark = changes.color("dark") {
            self.dark = dark
            elevatedDark = nil // the base's would be a shade of its own dark color
        }
        if let elevated = changes.color("elevatedDark") { elevatedDark = elevated }
    }
}

extension UITheme.Color.Components {
    init?(hex: String) {
        let digits = hex.utf8.dropFirst()
        guard hex.hasPrefix("#"), digits.count == 6 || digits.count == 8,
              digits.allSatisfy({ Character(UnicodeScalar($0)).isHexDigit }), let value = UInt32(hex.dropFirst(), radix: 16) else { return nil }
        self.init(rgb: digits.count == 8 ? value >> 8 : value)
        if digits.count == 8 { alpha = CGFloat(value & 255) / 255 }
    }
}

extension UITheme.Typography: _ThemePart {
    private static let names: [(String, UIFont.TextStyle)] = [
        ("extraLargeTitle", .extraLargeTitle), ("extraLargeTitle2", .extraLargeTitle2), ("largeTitle", .largeTitle),
        ("title1", .title1), ("title2", .title2), ("title3", .title3), ("headline", .headline), ("subheadline", .subheadline),
        ("body", .body), ("callout", .callout), ("footnote", .footnote), ("caption1", .caption1), ("caption2", .caption2),
    ]

    mutating func apply(_ changes: _ThemeChanges) {
        for key in changes.keys {
            guard let style = Self.names.first(where: { $0.0 == key })?.1 else {
                changes.reject(key, "isn't a text style: use \(Self.names.map(\.0).joined(separator: ", "))")
                continue
            }
            changes.change(&self[style], key)
        }
    }
}

extension UITheme.Typography.Style: _ThemePart {
    private static let weights: [(String, UIFont.Weight)] = [
        ("ultraLight", .ultraLight), ("thin", .thin), ("light", .light), ("regular", .regular), ("medium", .medium),
        ("semibold", .semibold), ("bold", .bold), ("heavy", .heavy), ("black", .black),
    ]

    /// A size, a weight or both. The weight is a name, or a number as `encode(to:)` writes it.
    mutating func apply(_ changes: _ThemeChanges) {
        changes.rejectKeys(except: ["size", "weight"])
        if let size = changes.value("size", CGFloat.self, expected: "a number") {
            if Self.isSize(size) { self.size = size } else { changes.reject("size", "isn't above 0 and at most 1000") }
        }
        let expected = "a weight: use \(Self.weights.map(\.0).joined(separator: ", "))"
        if changes.contains("weight"), !changes.isString("weight") {
            guard let number = changes.value("weight", CGFloat.self, expected: expected) else { return }
            if abs(number) <= 1 { weight = UIFont.Weight(rawValue: number) } else { changes.reject("weight", "isn't \(expected)") }
        } else if let name = changes.value("weight", String.self, expected: expected) {
            if let weight = Self.weights.first(where: { $0.0 == name })?.1 { self.weight = weight } else { changes.reject("weight", "isn't \(expected)") }
        }
    }
}

// MARK: - The packaged theme

extension UITheme {
    /// Where the app's theme comes from.
    enum _Source {
        /// Nothing has chosen one yet: the packaged file can.
        case none
        /// The packaged file, whose base theme the app hasn't registered yet.
        case waiting(Data)
        /// The packaged file, or the app's code, which wins from then on.
        case chosen
    }
    static let _source = _Locked<_Source>(.none)

    static let _assetName = "AndroidKit/theme.json"

    /// Makes the theme packaged with the app, if any, the current one, unless the app has already set one. It runs
    /// before the app's delegate is made.
    static func _readPackagedTheme(from platform: any Platform) {
        if case .none = _source.value, let file = platform.asset(named: _assetName) { _usePackagedTheme(Data(file)) }
        // The default theme follows the device too, and nothing has read the device's colors for it yet.
        if current.colors._followsDevice { MainActor.assumeIsolated { _screenLookDidChange() } }
    }

    private struct PackagedTheme: Decodable {
        let theme: UITheme
        init(from decoder: Decoder) throws { theme = try UITheme(from: decoder, needsBase: false) }
    }

    /// `isLastTry` gives up on a base theme that the app hasn't registered, instead of waiting for it.
    private static func _usePackagedTheme(_ file: Data, isLastTry: Bool = false) {
        do {
            _choose(try JSONDecoder().decode(PackagedTheme.self, from: file).theme, unlessChosen: true)
        } catch is _UnknownBase where !isLastTry {
            _source.withLock { if case .none = $0 { $0 = .waiting(file) } }
        } catch {
            let isUsed = _source.withLock { source in
                if case .chosen = source { return false }
                source = .chosen
                return true
            }
            guard isUsed else { return }
            let why = error is _UnknownBase ? ": base: \(error)" : " isn't a theme: \(error)"
            _logError("assets/\(_assetName)\(why), so the app uses \(_default.name)")
        }
    }

    /// Tries a packaged theme whose base wasn't registered for the last time, once the app's delegates have run.
    static func _finishReadingPackagedTheme() {
        if case .waiting(let file) = _source.value { _usePackagedTheme(file, isLastTry: true) }
    }

    // MARK: Themes by name

    private static let registered = _Locked<[String: UITheme]>([:])

    /// Makes `named(_:)` find the theme by its `name`, in place of any other theme with that name.
    ///
    /// The theme packaged with the app (`make apk THEME=Brand`) is looked for before the app's delegate is made. If it
    /// has to be registered first, do it by the time the delegate has finished launching and the first scene has
    /// connected: the app takes the theme as soon as it's registered, unless it has set `current`.
    public static func register(_ theme: UITheme) {
        registered.withLock { $0[theme.name.lowercased()] = theme }
        if case .waiting(let file) = _source.value { _usePackagedTheme(file) }
    }

    /// Undoes `register(_:)`, for tests.
    static func _forget(_ name: String) { registered.withLock { $0[name.lowercased()] = nil } }

    /// The theme with this name, in any case: one the app registered, `iOS`, `iOS Compatible`, `Material`, or a preset of the
    /// `UIKitThemes` module if the app links it.
    public static func named(_ name: String) -> UITheme? {
        let key = name.lowercased()
        if let theme = registered.value[key] { return theme }
        return [iOS, iOSCompatible, material].first { $0.name.lowercased() == key } ?? _preset(named: name)
    }

    /// The function that a module of presets, `UIKitThemes`, exports as `androidkit_theme_named`. UIKit finds it with
    /// `dlsym`, as it can't depend on that module. Public `@_cdecl` functions stay in libmain.so's dynamic symbols in
    /// release builds too, and apps that link the module don't have to import it.
    ///
    ///     bool androidkit_theme_named(const char *name, void *theme);
    ///
    ///     @_cdecl("androidkit_theme_named")
    ///     public func _themeNamed(_ name: UnsafePointer<CChar>, _ theme: UnsafeMutableRawPointer) -> Bool {
    ///         guard let found = … else { return false }
    ///         theme.initializeMemory(as: UITheme.self, to: found)
    ///         return true
    ///     }
    ///
    /// `name` is UTF-8, as the app wrote it: match it in any case. `theme` is uninitialized memory for one `UITheme`,
    /// which the function initializes if it has the preset, returning true, and otherwise leaves alone. It can be
    /// called on any thread. It must not call `UITheme.named(_:)` with a name that it doesn't have.
    typealias _PresetLookup = @convention(c) (UnsafePointer<CChar>, UnsafeMutableRawPointer) -> Bool

    private static let presetLookup: _PresetLookup? = dlsym(nil, "androidkit_theme_named").map { unsafeBitCast($0, to: _PresetLookup.self) }

    private static func _preset(named name: String) -> UITheme? { presetLookup.flatMap { _preset(named: name, from: $0) } }

    static func _preset(named name: String, from lookup: _PresetLookup) -> UITheme? {
        withUnsafeTemporaryAllocation(of: UITheme.self, capacity: 1) { memory in
            guard let theme = memory.baseAddress, lookup(name, UnsafeMutableRawPointer(theme)) else { return nil }
            return theme.move()
        }
    }
}
