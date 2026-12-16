import Foundation

/// The system's font list, kept in a file between launches. Android's `ASystemFontIterator_open` opens and reads
/// every installed font, which is one of the longest steps of a cold start, for a list that only changes when the
/// system or its fonts are updated.
public struct FontListCache: Sendable {
    /// Where the list is kept.
    public var path: String
    /// What the list depends on (the system's build and its font folders): a list saved under another key is ignored.
    public var key: String

    private static let header = "AndroidKit fonts 1"

    public init(path: String, key: String) {
        self.path = path
        // The key is one line of the file.
        self.key = String(key.map { $0.isNewline ? " " : $0 })
    }

    /// The saved list; otherwise (none saved, another key, a damaged file, or a font that's gone) what
    /// `enumerate` returns, saved for the next launch.
    public func fonts(orEnumerate enumerate: () -> [FontFile]) -> [FontFile] {
        if let saved = load() { return saved }
        let fonts = enumerate()
        if !fonts.isEmpty { save(fonts) }
        return fonts
    }

    private func load() -> [FontFile]? {
        guard let data = FileManager.default.contents(atPath: path) else { return nil }
        let lines = String(decoding: data, as: UTF8.self).split(separator: "\n", omittingEmptySubsequences: false)
        // The count and the end mark tell a whole file from a cut-off one.
        guard lines.count > 4, lines[0] == Self.header, lines[1] == key, let count = Int(lines[2]), count > 0,
              lines.count == count + 4, lines[count + 3] == "end" else { return nil }
        var fonts: [FontFile] = []
        fonts.reserveCapacity(count)
        var present: Set<Substring> = []
        for line in lines[3..<(count + 3)] {
            let fields = line.split(separator: "\t", omittingEmptySubsequences: false)
            guard fields.count == 6, let index = Int(fields[1]), let weight = Int(fields[2]) else { return nil }
            if present.insert(fields[0]).inserted, !FileManager.default.isReadableFile(atPath: String(fields[0])) { return nil }
            var axes: [FontFile.Axis] = []
            for axis in fields[5].split(separator: ",") {
                let parts = axis.split(separator: "=")
                guard parts.count == 2, let tag = UInt32(parts[0]), let bits = UInt32(parts[1]) else { return nil }
                axes.append(FontFile.Axis(tag: tag, value: Float(bitPattern: bits)))
            }
            // "-" is no locale, which isn't the same as an empty one.
            fonts.append(FontFile(path: String(fields[0]), index: index, weight: weight, italic: fields[3] == "1",
                                  locales: fields[4] == "-" ? nil : String(fields[4].dropFirst()), axes: axes))
        }
        return fonts
    }

    private func save(_ fonts: [FontFile]) {
        var text = "\(Self.header)\n\(key)\n\(fonts.count)\n"
        for font in fonts {
            let texts = [font.path, font.locales ?? ""]
            guard !texts.contains(where: { $0.contains { $0.isNewline || $0 == "\t" } }) else { return }
            let axes = font.axes.map { "\($0.tag)=\($0.value.bitPattern)" }.joined(separator: ",")
            text += "\(font.path)\t\(font.index)\t\(font.weight)\t\(font.italic ? 1 : 0)\t\(font.locales.map { "+" + $0 } ?? "-")\t\(axes)\n"
        }
        // Atomic, so a launch cut short leaves no half-written list. If it can't be written, the next launch enumerates again.
        try? Data((text + "end").utf8).write(to: URL(fileURLWithPath: path), options: .atomic)
    }
}
