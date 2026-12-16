import Foundation

/// A font file the system offers, as TextEngine needs it.
public struct FontSource: Hashable, Sendable {
    public var path: String
    public var index: Int
    public var family: String
    public var weight: Int
    public var italic: Bool
    public var locales: String?
    public var variations: [FontVariation]

    public init(path: String, index: Int = 0, family: String, weight: Int = 400, italic: Bool = false,
                locales: String? = nil, variations: [FontVariation] = []) {
        self.path = path
        self.index = index
        self.family = family
        self.weight = weight
        self.italic = italic
        self.locales = locales
        self.variations = variations
    }
}

/// The system's fonts: picks faces by family, weight and slant, and finds fallbacks for characters the
/// requested face lacks. Faces open lazily and stay cached.
///
/// Any number of threads can share a collection. `lock` guards the caches and is held only to read or add an entry,
/// never while a font file opens or is searched: threads that miss at the same time each do the work, and the first
/// to finish decides the entry, so everyone gets the same `FontFace` for a source (layout compares faces by identity).
public final class FontCollection: @unchecked Sendable {
    public let sources: [FontSource]
    /// The family used when a requested one isn't installed: Android's UI font.
    public let defaultFamily: String
    private let lock = NSLock()
    private var faces: [FontSource: FontFace] = [:]
    private var failed: Set<FontSource> = []
    private var fallbackCache: [FallbackKey: FontFace?] = [:]

    private struct FallbackKey: Hashable { var scalar: UInt32; var weight: Int; var italic: Bool }

    public init(sources: [FontSource], defaultFamily: String = "Roboto") {
        self.sources = sources
        self.defaultFamily = defaultFamily
    }

    public var families: [String] {
        var seen = Set<String>(), result: [String] = []
        for s in sources where seen.insert(s.family).inserted { result.append(s.family) }
        return result
    }

    public func open(_ source: FontSource) -> FontFace? {
        lock.lock()
        let cached = faces[source], hasFailed = cached == nil && failed.contains(source)
        lock.unlock()
        if cached != nil || hasFailed { return cached }
        let opened = FontFace(path: source.path, index: source.index, variations: source.variations)
        lock.lock()
        defer { lock.unlock() }
        if let face = faces[source] { return face }
        if let opened { faces[source] = opened } else { failed.insert(source) }
        return opened
    }

    /// The closest face: the family (case-insensitive, or the default family), then the slant, then the
    /// nearest weight, CSS-style (heavier first for bold requests, lighter first for light ones).
    public func face(family: String? = nil, weight: Int = 400, italic: Bool = false) -> FontFace? {
        let wanted = (family ?? defaultFamily).lowercased()
        var candidates = sources.filter { $0.family.lowercased() == wanted }
        if candidates.isEmpty { candidates = sources.filter { $0.family.lowercased() == defaultFamily.lowercased() } }
        if candidates.isEmpty { candidates = sources }
        let slanted = candidates.filter { $0.italic == italic }
        if !slanted.isEmpty { candidates = slanted }
        let ordered = candidates.sorted { score($0.weight, weight) < score($1.weight, weight) }
        for source in ordered {
            guard let face = open(source) else { continue }
            return varied(source, face, weight: weight, italic: italic) ?? face
        }
        return nil
    }

    /// The instance of a variable font at the requested weight and slant, when the nearest source isn't it.
    /// Android lists a variable font once (Roboto at 400), even though fonts.xml declares every weight.
    private func varied(_ source: FontSource, _ face: FontFace, weight: Int, italic: Bool) -> FontFace? {
        var instance = source
        func set(_ tag: String, _ value: Float) {
            let t = FontVariation(tag, 0).tag
            instance.variations.removeAll { $0.tag == t }
            instance.variations.append(FontVariation(tag: t, value: value))
        }
        if source.weight != weight, let axis = face.axis("wght") {
            set("wght", min(max(Float(weight), axis.minimum), axis.maximum))
            instance.weight = weight
        }
        if italic, !source.italic, let axis = face.axis("ital") {
            set("ital", axis.maximum)
            instance.italic = true
        } else if italic, !source.italic, let axis = face.axis("slnt") {
            set("slnt", axis.minimum)  // Negative slant leans right.
            instance.italic = true
        }
        return instance == source ? nil : open(instance)
    }

    private func score(_ have: Int, _ want: Int) -> Int {
        let d = have - want
        // Prefer the requested direction: heavier for weights above 500, lighter otherwise.
        if want > 500 { return d >= 0 ? d : 1000 - d }
        return d <= 0 ? -d : 1000 + d
    }

    /// A face that has `scalar`, preferring the nearest weight and slant, for when the requested face lacks it.
    public func fallback(for scalar: Unicode.Scalar, weight: Int = 400, italic: Bool = false) -> FontFace? {
        let key = FallbackKey(scalar: scalar.value, weight: weight, italic: italic)
        if let cached = lock.withLock({ fallbackCache[key] }) { return cached }
        // Check one face per file first (cheap), then the nearest instance of the file that has it.
        var seenFiles = Set<String>()
        var found: FontFace?
        for source in sources where seenFiles.insert(source.path + "#\(source.index)").inserted {
            guard let probe = open(source), probe.hasGlyph(for: scalar) else { continue }
            let siblings = sources.filter { $0.path == source.path && $0.index == source.index }
            let best = siblings.filter { $0.italic == italic }.min { score($0.weight, weight) < score($1.weight, weight) } ?? source
            found = open(best) ?? probe
            break
        }
        lock.withLock { fallbackCache[key] = .some(found) }
        return found
    }

    private var emojiCache: [UInt32: FontFace?] = [:]

    /// A color font that has `scalar`, for emoji presentation (an emoji sequence, a variation selector 16,
    /// or a character that defaults to emoji style). Nil if no color font has it.
    public func emojiFallback(for scalar: Unicode.Scalar) -> FontFace? {
        if let cached = lock.withLock({ emojiCache[scalar.value] }) { return cached }
        var seen = Set<String>()
        var found: FontFace?
        for source in sources where seen.insert(source.path + "#\(source.index)").inserted {
            guard let face = open(source), face.hasColorGlyphs, face.hasGlyph(for: scalar) else { continue }
            found = face
            break
        }
        lock.withLock { emojiCache[scalar.value] = .some(found) }
        return found
    }
}
