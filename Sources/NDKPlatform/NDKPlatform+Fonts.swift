#if os(Android)
import Android
import CAndroidNDK
import UIKitPlatform

extension NDKPlatform {
    public func fontFiles() -> [FontFile] {
        guard let cache = fontListCache else { return Self.enumerateFonts() }
        return cache.fonts(orEnumerate: Self.enumerateFonts)
    }

    /// What the system draws a Latin letter with in `sans-serif`, Android's default family: Roboto, or the
    /// manufacturer's font where it has replaced it.
    public func systemFontFile() -> FontFile? {
        let matcher = AFontMatcher_create()
        defer { AFontMatcher_destroy(matcher) }
        AFontMatcher_setStyle(matcher, 400, false)
        let text: [UInt16] = [0x61]
        // Never null: without a match it's the system's fallback font.
        let font = AFontMatcher_match(matcher, "sans-serif", text, UInt32(text.count), nil)
        defer { AFont_close(font) }
        return Self.fontFile(font)
    }

    /// The font list in the app's code cache folder, which Android empties when the app or the system is updated.
    /// System font updates between those change the font folders' modification times.
    private var fontListCache: FontListCache? {
        guard let data = filesPath,
              let build = NDKPlatform.systemProperty("ro.build.fingerprint"),
              data.hasSuffix("/files") else { return nil }
        let folders = ["/system/fonts", "/product/fonts", "/data/fonts/files", "/data/fonts/config"].map { path -> String in
            var info = stat()
            return stat(path, &info) == 0 ? "\(info.st_mtim.tv_sec).\(info.st_mtim.tv_nsec)" : "-"
        }
        return FontListCache(path: data.dropLast("files".count) + "code_cache/uikit-fonts",
                             key: ([build] + folders).joined(separator: " "))
    }

    private static func enumerateFonts() -> [FontFile] {
        guard let iterator = ASystemFontIterator_open() else { return [] }
        defer { ASystemFontIterator_close(iterator) }
        var result: [FontFile] = []
        while let font = ASystemFontIterator_next(iterator) {
            result.append(fontFile(font))
            AFont_close(font)
        }
        return result
    }

    private static func fontFile(_ font: OpaquePointer) -> FontFile {
        let axes = (0..<AFont_getAxisCount(font)).map {
            FontFile.Axis(tag: AFont_getAxisTag(font, UInt32($0)), value: AFont_getAxisValue(font, UInt32($0)))
        }
        return FontFile(path: String(cString: AFont_getFontFilePath(font)), index: Int(AFont_getCollectionIndex(font)),
                        weight: Int(AFont_getWeight(font)), italic: AFont_isItalic(font),
                        locales: AFont_getLocale(font).map { String(cString: $0) }, axes: axes)
    }
}
#endif
