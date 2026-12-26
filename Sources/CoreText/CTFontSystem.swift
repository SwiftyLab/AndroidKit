import Foundation
import TextEngine
import UIKitPlatform

/// The fonts CoreText and UIKit draw with: the platform's font files (on Android, `ASystemFontIterator`) and the
/// ones an app registers with `CTFontManagerRegisterFontsForURL` and its relatives. UIKit's fonts use the same
/// collection, so a registered font works with `UIFont(name:size:)` too.
public enum _CTFontSystem {
    private static let lock = NSLock()
    nonisolated(unsafe) private static var made: FontCollection?
    nonisolated(unsafe) private static var registeredSources: [_CTRegisteredFont] = []

    /// The collection once it's made; setting nil makes it again on the next use.
    public static var _collection: FontCollection? {
        get { lock.withLock { made } }
        set { lock.withLock { made = newValue } }
    }

    /// Made under the lock, so threads that want it at the same time get one collection. One made before a platform
    /// is installed (code that draws text before UIKit starts) has no fonts but the registered ones, and isn't
    /// kept, so the platform's fonts are read once there is one.
    public static var collection: FontCollection {
        lock.withLock {
            if let made { return made }
            let collection = makeCollection()
            if Platforms.current != nil { made = collection }
            return collection
        }
    }

    private static func makeCollection() -> FontCollection {
        let files = Platforms.current?.fontFiles() ?? []
        var sources = files.map {
            FontSource(path: $0.path, index: $0.index, family: $0.family, weight: $0.weight, italic: $0.italic,
                       locales: $0.locales, variations: $0.axes.map { TextEngine.FontVariation(tag: $0.tag, value: $0.value) })
        }
        sources += registeredSources.map(\.source)
        let c = FontCollection(sources: sources, defaultFamily: robotoFamily)
        // Color emoji are PNGs inside the font: decode them with the platform's image decoder.
        if FontFace.pngDecoder == nil { FontFace.pngDecoder = { Platforms.current?.decodeImage($0) } }
        return c
    }

    public static let robotoFamily = "Roboto"
    /// The family name the system font reports, as UIKit's `UIFont.familyName` does.
    public static let systemFamilyName = ".SFUI"
    public static let monospacedFamilies = ["RobotoMono", "DroidSansMono", "CutiveMono"]
    nonisolated(unsafe) private static var knownSystemFamily: String?

    /// The device's default sans-serif, which system fonts use: Roboto unless the manufacturer replaced it.
    public static var systemFamily: String {
        if let known = lock.withLock({ knownSystemFamily }) { return known }
        guard let platform = Platforms.current else { return robotoFamily }
        let found = platform.systemFontFile()?.family ?? robotoFamily
        lock.withLock { knownSystemFamily = found }
        return found
    }

    /// Forgets the system family, for tests that change the platform.
    public static func _resetSystemFamily() { lock.withLock { knownSystemFamily = nil } }

    /// The monospaced family the system has, or the system family.
    static var monospacedFamily: String {
        let families = collection.families
        return monospacedFamilies.first(where: families.contains) ?? systemFamily
    }

    /// A serif family: Noto Serif on Android.
    static var serifFamily: String {
        let families = collection.families
        return ["NotoSerif", "Noto Serif", "DroidSerif", "serif"].first(where: families.contains) ?? systemFamily
    }

    static let styleNames: [Int: String] = [100: "Thin", 200: "ExtraLight", 300: "Light", 400: "Regular", 500: "Medium",
                                            600: "SemiBold", 700: "Bold", 800: "ExtraBold", 900: "Black"]

    /// Core Text's weight scale (−1...1, as `UIFont.Weight`) to CSS weights (100...900).
    static func cssWeight(_ w: CGFloat) -> Int {
        let table: [(CGFloat, Int)] = [(-0.8, 100), (-0.6, 200), (-0.4, 300), (0, 400), (0.23, 500), (0.3, 600),
                                       (0.4, 700), (0.56, 800), (0.62, 900)]
        var best = table[0]
        for entry in table where abs(entry.0 - w) < abs(best.0 - w) { best = entry }
        return best.1
    }

    static func ctWeight(_ css: Int) -> CGFloat {
        switch css {
        case ..<150: return -0.8
        case ..<250: return -0.6
        case ..<350: return -0.4
        case ..<450: return 0
        case ..<550: return 0.23
        case ..<650: return 0.3
        case ..<750: return 0.4
        case ..<850: return 0.56
        default: return 0.62
        }
    }

    // MARK: Registered fonts

    /// The registered fonts, in the order they were registered.
    static var registered: [_CTRegisteredFont] { lock.withLock { registeredSources } }

    /// Adds fonts to the collection; false for those already there.
    static func register(_ fonts: [_CTRegisteredFont]) -> [Bool] {
        let results: [Bool] = lock.withLock {
            var results: [Bool] = []
            for font in fonts {
                if registeredSources.contains(where: { $0.source.path == font.source.path && $0.source.index == font.source.index }) {
                    results.append(false)
                } else {
                    registeredSources.append(font)
                    results.append(true)
                }
            }
            if results.contains(true) { made = nil }
            return results
        }
        if results.contains(true) { postChange() }
        return results
    }

    /// Removes the registered fonts from `path`; false when there were none.
    static func unregister(path: String) -> Bool {
        let removed: Bool = lock.withLock {
            let before = registeredSources.count
            registeredSources.removeAll { $0.source.path == path }
            let removed = registeredSources.count != before
            if removed { made = nil }
            return removed
        }
        if removed { postChange() }
        return removed
    }

    private static func postChange() {
        NotificationCenter.default.post(name: Notification.Name(kCTFontManagerRegisteredFontsChangedNotification as String), object: nil)
    }

    /// The registered font whose PostScript name is `name`.
    static func registeredFont(postScriptName name: String) -> _CTRegisteredFont? {
        registered.first { $0.postScriptName.caseInsensitiveCompare(name) == .orderedSame }
    }

    /// The registered face that has `family`, weight and slant, for `UIFont` to look up by PostScript name.
    public static func _registeredFace(postScriptName name: String) -> (family: String, weight: Int, italic: Bool)? {
        registeredFont(postScriptName: name).map { ($0.source.family, $0.source.weight, $0.source.italic) }
    }
}

/// A font file an app registered, with the names it reports.
struct _CTRegisteredFont: Sendable {
    var source: FontSource
    var postScriptName: String
    var url: URL
}
