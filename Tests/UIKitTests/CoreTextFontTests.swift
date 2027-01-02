import Foundation
import Testing
@testable import UIKit
import CoreText
import Rasterizer
import TextEngine
import UIKitPlatform

/// The rows and columns of `bitmap` that have any ink.
private func ink(_ bitmap: Bitmap) -> (rows: [Int], columns: [Int]) {
    var rows = Set<Int>(), columns = Set<Int>()
    for y in 0..<bitmap.height {
        for x in 0..<bitmap.width where bitmap.pixels[(y * bitmap.width + x) * 4 + 3] > 0 {
            rows.insert(y)
            columns.insert(x)
        }
    }
    return (rows.sorted(), columns.sorted())
}

/// Code written as for iOS, which must compile unchanged.
private enum IOSStyle {
    static func glyphs(_ font: CTFont, _ text: String) -> [CGGlyph] {
        let characters = Array(text.utf16)
        var glyphs = [CGGlyph](repeating: 0, count: characters.count)
        _ = CTFontGetGlyphsForCharacters(font, characters, &glyphs, characters.count)
        return glyphs
    }

    static func centered() -> CTParagraphStyle {
        var alignment = CTTextAlignment.center
        var spacing: CGFloat = 6
        return withUnsafeBytes(of: &alignment) { a in
            withUnsafeBytes(of: &spacing) { s in
                let settings = [CTParagraphStyleSetting(spec: .alignment, valueSize: MemoryLayout<CTTextAlignment>.size, value: a.baseAddress!),
                                CTParagraphStyleSetting(spec: .paragraphSpacing, valueSize: MemoryLayout<CGFloat>.size, value: s.baseAddress!)]
                return CTParagraphStyleCreate(settings, settings.count)
            }
        }
    }

    static func register(_ url: URL) -> (Bool, CFError?) {
        var error: Unmanaged<CFError>?
        let ok = CTFontManagerRegisterFontsForURL(url as CFURL, .process, &error)
        return (ok, error?.takeRetainedValue())
    }
}

extension SharedStateTests {
/// CoreText's fonts, descriptors, collections, font manager, paragraph styles and glyph runs, on the system's font
/// files (the container's DejaVu fonts on Linux).
@MainActor @Suite(.serialized) struct CoreTextFontTests {
    let platform = HeadlessPlatform()

    init() {
        Platforms.current = platform
        _Fonts._collection = nil
    }

    private var hasFonts: Bool { !_Fonts.collection.sources.isEmpty }
    /// Android's alphabetically first family can be an icon font. The glyph fixtures use Latin text.
    private var family: String {
        let families = _Fonts.collection.families
        return families.contains("Roboto") ? "Roboto" : families.sorted().first ?? "Roboto"
    }

    @Test func defaultRunMetricsAndBlankGlyphBoundsRemainDistinct() throws {
        try #require(hasFonts)
        _UIKitTextEngine.install()
        let line = CTLineCreateWithAttributedString(NSAttributedString(string: "Gate 3"))
        let run = try #require((CTLineGetGlyphRuns(line) as? [CTRun])?.first)
        #expect(CTRunGetGlyphCount(run) == 6)
        #expect(CTRunGetTypographicBounds(run, CFRange(), nil, nil, nil) > 0)
        let font = CTFontCreateWithName("ExamplePSMT" as CFString, 16, nil)
        let blank = IOSStyle.glyphs(font, " ")
        #expect(CTFontGetBoundingRectsForGlyphs(font, .horizontal, blank, nil, blank.count) == .zero)
        #expect(CTFontGetAdvancesForGlyphs(font, .horizontal, blank, nil, blank.count) > 0)

        final class UnresolvedFont: CTFont, @unchecked Sendable {
            override var _ctFace: FontFace? { nil }
        }
        let unresolved = UnresolvedFont(_spec: _CTFontSpec(family: "Custom Mono", size: 17))
        #expect(CTFontGetSymbolicTraits(unresolved).contains(.traitMonoSpace))
        let chosen = CTFontCreateForString(unresolved, "A" as CFString, CFRange(location: 0, length: 1))
        #expect(chosen === unresolved)
        let descriptor = CTFontDescriptorCreateWithAttributes([kCTFontNameAttribute: "---"] as [NSString: Any] as CFDictionary)
        let required = Set([kCTFontNameAttribute as String]) as NSSet
        #expect(CTFontDescriptorCreateMatchingFontDescriptor(descriptor, required) == nil)
        var callbacks = CTRunDelegateCallbacks(version: 999, dealloc: { _ in }, getAscent: { _ in 1 },
                                               getDescent: { _ in 1 }, getWidth: { _ in 2 })
        #expect(CTRunDelegateCreate(&callbacks, nil) == nil)
    }

    @Test func fontsHaveMetricsNamesAndGlyphs() throws {
        try #require(hasFonts)
        let font = CTFontCreateWithName(family as CFString, 20, nil)
        #expect(CTFontGetSize(font) == 20)
        #expect(CTFontGetAscent(font) > 10 && CTFontGetDescent(font) > 2)
        #expect(CTFontGetUnitsPerEm(font) >= 1000)
        #expect(CTFontGetGlyphCount(font) > 100)
        #expect(CTFontCopyFamilyName(font) == family)
        #expect(CTFontGetCapHeight(font) > CTFontGetXHeight(font))
        #expect(CTFontGetUnderlineThickness(font) > 0 && CTFontGetUnderlinePosition(font) < 0)
        let glyphs = IOSStyle.glyphs(font, "Hi")
        #expect(glyphs.allSatisfy { $0 != 0 })
        // Android's Roboto uses a format 3 post table, which omits glyph names.
        let post = try #require(CTFontCopyTable(font, CTFontTableTag(kCTFontTablePost), [])) as Data
        if post.starts(with: [0, 3, 0, 0]) {
            #expect(CTFontCopyNameForGlyph(font, glyphs[0]) == nil)
            #expect(CTFontGetGlyphWithName(font, "H") == 0)
        } else {
            #expect(CTFontCopyNameForGlyph(font, glyphs[0]) == "H")
            #expect(CTFontGetGlyphWithName(font, "H") == glyphs[0])
        }
        var advances = [CGSize](repeating: .zero, count: 2)
        let total = CTFontGetAdvancesForGlyphs(font, .horizontal, glyphs, &advances, 2)
        #expect(total > 10 && abs(total - Double(advances[0].width + advances[1].width)) < 0.001)
        var rects = [CGRect](repeating: .zero, count: 2)
        let box = CTFontGetBoundingRectsForGlyphs(font, .horizontal, glyphs, &rects, 2)
        // The capital H stands on the baseline and is about cap height tall.
        #expect(abs(rects[0].minY) < 0.5 && abs(rects[0].height - CTFontGetCapHeight(font)) < 1)
        let path = try #require(CTFontCreatePathForGlyph(font, glyphs[0], nil))
        #expect(abs(path.boundingBox.width - rects[0].width) < 0.5)
        #expect(box.width >= rects[0].width)
        let characters = try #require(CTFontCopyCharacterSet(font) as CharacterSet?)
        #expect(characters.contains("A") && !characters.contains("\u{E000}"))
        #expect(!(CTFontCopyAvailableTables(font, []) ?? []).isEmpty)
        #expect(CTFontHasTable(font, CTFontTableTag(kCTFontTableHead)))
        let head = try #require(CTFontCopyTable(font, CTFontTableTag(kCTFontTableHead), []))
        #expect(head.length == 54)
    }

    @Test func uiFontsAreCoreTextFonts() throws {
        try #require(hasFonts)
        let ui = UIFont.systemFont(ofSize: 17, weight: .bold)
        let ct: CTFont = ui
        #expect(CTFontGetSize(ct) == 17)
        #expect(abs(CTFontGetAscent(ct) - ui.ascender) < 0.001)
        #expect(CTFontCopyPostScriptName(ct) == ui.fontName)
        #expect(CTFontGetSymbolicTraits(ct).contains(.traitBold))
        #expect(CTFontCopyFamilyName(ct) == ui.familyName)
        // Once UIKit's engine is there, CoreText's fonts are UIKit's, so they work in labels too.
        _UIKitTextEngine.install()
        let made = CTFontCreateWithName(family as CFString, 14, nil)
        #expect(made is UIFont)
        #expect((made as? UIFont)?.pointSize == 14)
        let descriptor: CTFontDescriptor = ui.fontDescriptor
        #expect(CTFontGetSize(CTFontCreateWithFontDescriptor(descriptor, 0, nil)) == 17)
    }

    @Test func uiFontTypesAndNamesFallBack() {
        let system = CTFontCreateUIFontForLanguage(.system, 0, nil)
        #expect(system.map(CTFontGetSize) == 13)
        #expect(CTFontCreateUIFontForLanguage(.emphasizedSystem, 0, nil).map { CTFontGetSymbolicTraits($0).contains(.traitBold) } == true)
        #expect(CTFontCreateUIFontForLanguage(.none, 12, nil) == nil)
        #expect(system.map(CTFontCopyPostScriptName) == ".SFUI-Regular")
        // An unknown name gives the system's sans serif at the size asked, as iOS gives Helvetica.
        let unknown = CTFontCreateWithName("NoSuchFont-Bold" as CFString, 0, nil)
        #expect(CTFontGetSize(unknown) == 12)
        #expect(CTFontGetSymbolicTraits(unknown).contains(.traitBold))
        let swiftInit = CTFont("Helvetica" as CFString, size: 15)
        #expect(CTFontGetSize(swiftInit) == 15)
        #expect(CTFontGetSize(CTFont(.label, size: 0)) == 10)
    }

    @Test func descriptorsMatchInstalledFaces() throws {
        try #require(hasFonts)
        let bold = CTFontDescriptorCreateWithAttributes([
            kCTFontFamilyNameAttribute: family,
            kCTFontTraitsAttribute: [kCTFontSymbolicTrait: CTFontSymbolicTraits.traitBold.rawValue],
        ] as [NSString: Any] as CFDictionary)
        let font = CTFontCreateWithFontDescriptor(bold, 18, nil)
        #expect(CTFontGetSymbolicTraits(font).contains(.traitBold))
        #expect(CTFontGetSize(font) == 18)
        let copy = try #require(CTFontDescriptorCreateCopyWithSymbolicTraits(bold, [], .traitBold))
        #expect(!CTFontGetSymbolicTraits(CTFontCreateWithFontDescriptor(copy, 18, nil)).contains(.traitBold))
        let matches = try #require(CTFontDescriptorCreateMatchingFontDescriptors(
            CTFontDescriptorCreateWithAttributes([kCTFontFamilyNameAttribute: family] as [NSString: Any] as CFDictionary), nil) as? [CTFontDescriptor])
        let expected = _Fonts.collection.sources.filter { $0.family == family }.count
        #expect(matches.count == expected)
        #expect(CTFontDescriptorCopyAttribute(matches[0], kCTFontFamilyNameAttribute) as? String == family)
        let mandatory = Set([kCTFontFamilyNameAttribute as String]) as NSSet
        #expect(CTFontDescriptorCreateMatchingFontDescriptor(
            CTFontDescriptorCreateWithAttributes([kCTFontFamilyNameAttribute: "NoSuchFamily"] as [NSString: Any] as CFDictionary), mandatory) == nil)
        let sized = CTFontDescriptorCreateWithNameAndSize(family as CFString, 30)
        #expect(CTFontGetSize(CTFontCreateWithFontDescriptor(sized, 0, nil)) == 30)
        let traits = try #require(CTFontCopyTraits(font) as? [String: Any])
        #expect(((traits[kCTFontWeightTrait as String] as? NSNumber)?.doubleValue ?? 0) > 0.3)
    }

    @Test func collectionsAndTheFontManagerListTheSystemFonts() throws {
        try #require(hasFonts)
        let all = CTFontCollectionCreateFromAvailableFonts(nil)
        let descriptors = try #require(CTFontCollectionCreateMatchingFontDescriptors(all) as? [CTFontDescriptor])
        #expect(descriptors.count == Set(_Fonts.collection.sources.map { "\($0.family)\($0.weight)\($0.italic)" }).count)
        let families = try #require(CTFontManagerCopyAvailableFontFamilyNames() as? [NSString]).map { $0 as String }
        #expect(families.contains(family))
        let names = CTFontCollectionCopyFontAttribute(all, kCTFontFamilyNameAttribute, .unique)
        #expect(names.count == families.count)
        let query = CTFontCollectionCreateWithFontDescriptors(
            [CTFontDescriptorCreateWithAttributes([kCTFontFamilyNameAttribute: family] as [NSString: Any] as CFDictionary)], nil)
        let sorted = try #require(CTFontCollectionCreateMatchingFontDescriptorsSortedWithCallback(query, nil, nil) as? [CTFontDescriptor])
        #expect(sorted.allSatisfy { CTFontDescriptorCopyAttribute($0, kCTFontFamilyNameAttribute) as? String == family })
    }

    @Test func registeredFontsWorkByPostScriptName() throws {
        try #require(hasFonts)
        let source = try #require(_Fonts.collection.sources.first)
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("ct-register-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appendingPathComponent("Custom.ttf")
        try FileManager.default.copyItem(atPath: source.path, toPath: url.path)
        let face = try #require(FontFace(path: url.path))
        let descriptors = try #require(CTFontManagerCreateFontDescriptorsFromURL(url as CFURL) as? [CTFontDescriptor])
        #expect(CTFontDescriptorCopyAttribute(descriptors[0], kCTFontNameAttribute) as? String == face.postScriptName)
        var changed = false
        let observer = NotificationCenter.default.addObserver(
            forName: Notification.Name(kCTFontManagerRegisteredFontsChangedNotification as String), object: nil, queue: nil) { _ in changed = true }
        defer { NotificationCenter.default.removeObserver(observer) }
        let (ok, error) = IOSStyle.register(url)
        #expect(ok && error == nil && changed)
        let again = IOSStyle.register(url)
        #expect(!again.0 && again.1?.code == CTFontManagerError.alreadyRegistered.rawValue)
        let font = CTFontCreateWithName(face.postScriptName as CFString, 22, nil)
        #expect(CTFontCopyPostScriptName(font) == face.postScriptName)
        let ui = try #require(UIFont(name: face.postScriptName, size: 22))
        #expect(ui.fontName == face.postScriptName)
        #expect(_Fonts.collection.families.contains(face.familyName))
        #expect((CTFontManagerCopyRegisteredFontDescriptors(.process, true) as? [CTFontDescriptor])?.count == 1)
        var unregisterError: Unmanaged<CFError>?
        #expect(CTFontManagerUnregisterFontsForURL(url as CFURL, .process, &unregisterError))
        #expect(!CTFontManagerUnregisterFontsForURL(url as CFURL, .process, &unregisterError))
        #expect(unregisterError?.takeRetainedValue().code == CTFontManagerError.notRegistered.rawValue)
        // A font from data works without registering.
        let data = try Data(contentsOf: url)
        let fromData = try #require(CTFontManagerCreateFontDescriptorFromData(data as CFData))
        let dataFont = CTFontCreateWithFontDescriptor(fromData, 16, nil)
        #expect(CTFontGetGlyphCount(dataFont) == face.glyphCount)
    }

    /// A bundle whose Info.plist lists `fonts` under UIAppFonts, with a copy of an installed font at each of `files`.
    private func appBundle(fonts: [String], files: [String]) throws -> (Bundle, String, FontFace) {
        let source = try #require(_Fonts.collection.sources.first)
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("app-fonts-\(UUID().uuidString).app").path
        for file in files {
            let path = (folder as NSString).appendingPathComponent(file)
            try FileManager.default.createDirectory(atPath: (path as NSString).deletingLastPathComponent, withIntermediateDirectories: true)
            try FileManager.default.copyItem(atPath: source.path, toPath: path)
        }
        try FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: true)
        let info: [String: Any] = ["CFBundleIdentifier": "com.example.fonts", "UIAppFonts": fonts]
        try PropertyListSerialization.data(fromPropertyList: info, format: .xml, options: 0)
            .write(to: URL(fileURLWithPath: folder + "/Info.plist"))
        let bundle = try #require(Bundle(path: folder))
        let face = try #require(FontFace(path: source.path))
        return (bundle, folder, face)
    }

    private func unregister(_ folder: String, _ files: [String]) {
        for file in files {
            CTFontManagerUnregisterFontsForURL(URL(fileURLWithPath: (folder as NSString).appendingPathComponent(file)) as CFURL, .process, nil)
        }
    }

    private var registeredCount: Int { (CTFontManagerCopyRegisteredFontDescriptors(.process, true) as? [CTFontDescriptor])?.count ?? 0 }

    @Test func infoPlistAppFontsAreRegistered() throws {
        try #require(hasFonts)
        // One font at the path UIAppFonts gives, one only by its file name in a folder, one the bundle lacks.
        // (Not "Resources/": Foundation on Linux then looks for the Info.plist inside it.)
        let files = ["Sample-Bold.otf", "Typefaces/Sample-Italic.otf"]
        let (bundle, folder, face) = try appBundle(fonts: ["Sample-Bold.otf", "Fonts/Sample-Italic.otf", "Missing.otf"],
                                                   files: files)
        defer { unregister(folder, files); try? FileManager.default.removeItem(atPath: folder) }
        #expect(registeredCount == 0)
        let registered = _CTFontSystem._registerAppFonts(in: bundle)
        #expect(registered == ["Sample-Bold.otf", "Fonts/Sample-Italic.otf"])
        #expect(platform.logs.contains { $0.0 == .warning && $0.1.contains("Missing.otf") })
        #expect(registeredCount == 2)
        let font = try #require(UIFont(name: face.postScriptName, size: 17))
        #expect(font.fontName == face.postScriptName)
        #expect(font.familyName == face.familyName)
        #expect(font.pointSize == 17)
        // Registering again adds nothing.
        #expect(_CTFontSystem._registerAppFonts(in: bundle).isEmpty)
    }

    /// Android's Foundation gives the app's main bundle no info dictionary, though its folder has an `Info.plist`:
    /// the fonts are still found, from the file. (Here the bundle reads its info dictionary before the file is
    /// written, as that one does.)
    @Test func appFontsAreReadFromTheFileWhenTheBundleHasNoInfoDictionary() throws {
        try #require(hasFonts)
        let source = try #require(_Fonts.collection.sources.first)
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("bare-fonts-\(UUID().uuidString).app").path
        try FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: true)
        try FileManager.default.copyItem(atPath: source.path, toPath: folder + "/Sample-Bold.otf")
        defer { unregister(folder, ["Sample-Bold.otf"]); try? FileManager.default.removeItem(atPath: folder) }
        let bundle = try #require(Bundle(path: folder))
        _ = bundle.infoDictionary
        let info: [String: Any] = ["CFBundleIdentifier": "com.example.bare", "UIAppFonts": ["Sample-Bold.otf"]]
        try PropertyListSerialization.data(fromPropertyList: info, format: .xml, options: 0)
            .write(to: URL(fileURLWithPath: folder + "/Info.plist"))
        let face = try #require(FontFace(path: source.path))
        #expect(_CTFontSystem._registerAppFonts(in: bundle) == ["Sample-Bold.otf"])
        #expect(UIFont(name: face.postScriptName, size: 17)?.familyName == face.familyName)
    }

    /// Records what `UIFont(name:size:)` gives when the app has finished launching.
    final class FontsAppDelegate: UIResponder, UIApplicationDelegate {
        nonisolated(unsafe) static var postScriptName = ""
        nonisolated(unsafe) static var found: (name: String, family: String)?
        func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
            Self.found = UIFont(name: Self.postScriptName, size: 17).map { ($0.fontName, $0.familyName) }
            return true
        }
    }

    @Test func appFontsWorkWhenTheAppHasFinishedLaunching() throws {
        try #require(hasFonts)
        let (bundle, folder, face) = try appBundle(fonts: ["Sample-Bold.otf"], files: ["Sample-Bold.otf"])
        let system = HeadlessSystem()
        system.filesDirectory = (NSTemporaryDirectory() as NSString).appendingPathComponent("uikit-tests-\(UUID().uuidString)")
        SystemPlatforms.override = system
        UIApplication._appFontsBundle = bundle
        defer {
            UIApplication._appFontsBundle = nil
            SystemPlatforms.override = nil
            unregister(folder, ["Sample-Bold.otf"])
            try? FileManager.default.removeItem(atPath: folder)
            if let files = system.filesDirectory { try? FileManager.default.removeItem(atPath: files) }
        }
        FontsAppDelegate.postScriptName = face.postScriptName
        FontsAppDelegate.found = nil
        _UIApplicationRun(delegateType: FontsAppDelegate.self)
        let found = try #require(FontsAppDelegate.found)
        #expect(found.name == face.postScriptName)
        #expect(found.family == face.familyName)
        #expect(registeredCount == 1)
    }

    @Test func paragraphStylesRoundTripAndAlignFrames() throws {
        let style = IOSStyle.centered()
        var alignment = CTTextAlignment.left
        #expect(CTParagraphStyleGetValueForSpecifier(style, .alignment, MemoryLayout<CTTextAlignment>.size, &alignment))
        #expect(alignment == .center)
        var spacing: CGFloat = 0
        #expect(CTParagraphStyleGetValueForSpecifier(style, .paragraphSpacing, MemoryLayout<CGFloat>.size, &spacing))
        #expect(spacing == 6)
        var mode = CTLineBreakMode.byClipping
        #expect(CTParagraphStyleGetValueForSpecifier(style, .lineBreakMode, MemoryLayout<CTLineBreakMode>.size, &mode))
        #expect(mode == .byWordWrapping)
        #expect(CTParagraphStyleCreateCopy(style) == style)
        try #require(hasFonts)
        let font = UIFont.systemFont(ofSize: 14)
        let text = NSAttributedString(string: "Hi", attributes: [.font: font, NSAttributedString.Key(kCTParagraphStyleAttributeName as String): style])
        let frame = CTFramesetterCreateFrame(CTFramesetterCreateWithAttributedString(text), CFRange(), CGPath(rect: CGRect(x: 0, y: 0, width: 200, height: 50), transform: nil), nil)
        var origin = CGPoint.zero
        CTFrameGetLineOrigins(frame, CFRange(location: 0, length: 1), &origin)
        // Centered: the short line starts well inside the frame.
        #expect(origin.x > 50)
        #expect(CTFrameGetFrameAttributes(frame) == nil)
    }

    @Test func standAloneCoreTextFontDrawsWithTheAttributedUIKitColor() throws {
        try #require(hasFonts)
        _UIKitTextEngine.install()
        let font = CTFont(_spec: _CTFontSpec(family: family, size: 24))
        let color = NSAttributedString.Key(kCTForegroundColorAttributeName as String)
        let text = NSAttributedString(string: "Hi", attributes: [.font: font, color: UIColor.red])
        let line = CTLineCreateWithAttributedString(text)
        let run = try #require((CTLineGetGlyphRuns(line) as? [CTRun])?.first)
        #expect(CTRunGetGlyphCount(run) == 2)
        #expect(CTLineGetTypographicBounds(line, nil, nil, nil) > 0)
        let context = try #require(CGContext(data: nil, width: 60, height: 60, bitsPerComponent: 8, bytesPerRow: 240,
                                              space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: 0))
        context.textPosition = CGPoint(x: 4, y: 20)
        CTRunDraw(run, context, CFRange())
        let pixels = try #require(context.makeImage()).bitmap.pixels
        #expect(stride(from: 0, to: pixels.count, by: 4).contains {
            pixels[$0] > 180 && pixels[$0 + 1] < 60 && pixels[$0 + 2] < 60 && pixels[$0 + 3] > 180
        })
    }

    @Test func runsHaveShapedGlyphs() throws {
        try #require(hasFonts)
        let font = CTFontCreateWithName(family as CFString, 20, nil)
        let line = CTLineCreateWithAttributedString(NSAttributedString(string: "Hello", attributes: [NSAttributedString.Key(kCTFontAttributeName as String): font]))
        let run = try #require((CTLineGetGlyphRuns(line) as? [CTRun])?.first)
        let count = CTRunGetGlyphCount(run)
        #expect(count == 5)
        var glyphs = [CGGlyph](repeating: 0, count: count)
        var positions = [CGPoint](repeating: .zero, count: count)
        var advances = [CGSize](repeating: .zero, count: count)
        var indices = [Int](repeating: 0, count: count)
        CTRunGetGlyphs(run, CFRange(), &glyphs)
        CTRunGetPositions(run, CFRange(), &positions)
        CTRunGetAdvances(run, CFRange(), &advances)
        CTRunGetStringIndices(run, CFRange(), &indices)
        #expect(glyphs == IOSStyle.glyphs(font, "Hello"))
        #expect(indices == [0, 1, 2, 3, 4])
        #expect(zip(positions, positions.dropFirst()).allSatisfy { $0.x < $1.x })
        let width = advances.reduce(0) { $0 + $1.width }
        #expect(abs(Double(width) - CTLineGetTypographicBounds(line, nil, nil, nil)) < 1)
        #expect(CTRunGetGlyphsPtr(run)?[0] == glyphs[0])
        #expect(CTRunGetStatus(run).isEmpty)
        let ink = CTLineGetImageBounds(line, nil)
        #expect(ink.width > 0 && ink.width <= CGFloat(CTLineGetTypographicBounds(line, nil, nil, nil)) + 1)
        #expect(ink.minY >= -1 && ink.maxY > CTFontGetCapHeight(font) - 1)
        var carets: [(Double, CFIndex, Bool)] = []
        CTLineEnumerateCaretOffsets(line) { offset, index, leading, _ in carets.append((offset, index, leading)) }
        #expect(carets.count == 10 && carets[0].1 == 0 && carets[0].2 && !carets[1].2)
    }

    @Test func linesTruncateJustifyAndBreak() throws {
        try #require(hasFonts)
        let font = UIFont.systemFont(ofSize: 16)
        let text = NSAttributedString(string: "The quick brown fox jumps over the lazy dog", attributes: [.font: font])
        let line = CTLineCreateWithAttributedString(text)
        let token = CTLineCreateWithAttributedString(NSAttributedString(string: "\u{2026}", attributes: [.font: font]))
        let truncated = try #require(CTLineCreateTruncatedLine(line, 120, .end, token))
        #expect(CTLineGetTypographicBounds(truncated, nil, nil, nil) <= 120.5)
        let truncatedRun = try #require((CTLineGetGlyphRuns(truncated) as? [CTRun])?.last)
        #expect(CTRunGetStringRange(truncatedRun).length > 0)
        #expect(CTLineCreateTruncatedLine(line, 2, .end, token) == nil)
        let short = CTLineCreateWithAttributedString(NSAttributedString(string: "a b c", attributes: [.font: font]))
        let justified = try #require(CTLineCreateJustifiedLine(short, 1, 200))
        #expect(abs(CTLineGetTypographicBounds(justified, nil, nil, nil) - 200) < 2)
        let typesetter = CTTypesetterCreateWithAttributedString(text)
        let fits = CTTypesetterSuggestLineBreak(typesetter, 0, 100)
        #expect(fits > 0 && fits < text.length)
        let next = CTTypesetterCreateLine(typesetter, CFRange(location: fits, length: 5))
        #expect(CTLineGetStringRange(next).location == fits)
        let clusters = CTTypesetterSuggestClusterBreak(typesetter, 0, 30)
        #expect(clusters > 0 && clusters < fits)
        #expect(CTFramesetterGetTypesetter(CTFramesetterCreateWithTypesetter(typesetter)) === typesetter)
        let bounds = CTLineGetBoundsWithOptions(line, [])
        #expect(abs(bounds.width - CGFloat(CTLineGetTypographicBounds(line, nil, nil, nil))) < 0.001)
    }

    @Test func glyphsDrawInTheFillColor() throws {
        try #require(hasFonts)
        let font = CTFontCreateWithName(family as CFString, 30, nil)
        let ctx = try #require(CGContext(data: nil, width: 60, height: 60, bitsPerComponent: 8, bytesPerRow: 240,
                                         space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: 0))
        ctx.setFillColor(CGColor(red: 1, green: 0, blue: 0, alpha: 1))
        let glyphs = IOSStyle.glyphs(font, "H")
        CTFontDrawGlyphs(font, glyphs, [CGPoint(x: 10, y: 20)], 1, ctx)
        let bitmap = try #require(ctx.makeImage()).bitmap
        let (rows, columns) = ink(bitmap)
        // y up: the baseline is 20 points from the bottom, and the H stands on it.
        try #require(!rows.isEmpty && !columns.isEmpty)
        #expect(rows.last! <= 60 - 20 + 1 && rows.first! < 60 - 20 - 15)
        #expect(columns.first! >= 10)
        let i = (rows[rows.count / 2] * 60 + columns.first! + 1) * 4
        #expect(bitmap.pixels[i] > 200 && bitmap.pixels[i + 1] < 40)
    }

    @Test func glyphInfosRubyAndRunDelegatesKeepTheirValues() throws {
        let info = try #require(CTGlyphInfoCreateWithCharacterIdentifier(42, .identityMapping, "x" as CFString))
        #expect(CTGlyphInfoGetCharacterIdentifier(info) == 42 && CTGlyphInfoGetGlyph(info) == 42)
        let ruby = CTRubyAnnotationCreateWithAttributes(.center, .auto, .before, "かな" as CFString,
                                                        [kCTRubyAnnotationSizeFactorAttributeName: 0.4] as [NSString: Any] as CFDictionary)
        #expect(CTRubyAnnotationGetTextForPosition(ruby, .before) == "かな")
        #expect(CTRubyAnnotationGetTextForPosition(ruby, .after) == nil)
        #expect(abs(CTRubyAnnotationGetSizeFactor(ruby) - 0.4) < 0.0001)
        var callbacks = CTRunDelegateCallbacks(version: kCTRunDelegateVersion1, dealloc: { _ in }, getAscent: { _ in 20 },
                                               getDescent: { _ in 5 }, getWidth: { _ in 40 })
        let delegate = try #require(CTRunDelegateCreate(&callbacks, nil))
        try #require(hasFonts)
        let font = UIFont.systemFont(ofSize: 12)
        let text = NSAttributedString(string: "\u{FFFC}", attributes: [.font: font, NSAttributedString.Key(kCTRunDelegateAttributeName as String): delegate])
        // The delegate's width is reserved in the line.
        #expect(abs(CTLineGetTypographicBounds(CTLineCreateWithAttributedString(text), nil, nil, nil) - 40) < 1)
        let tab = CTTextTabCreate(.right, 100, nil)
        #expect(CTTextTabGetAlignment(tab) == .right && CTTextTabGetLocation(tab) == 100)
    }

    @Test func attributedStringScopesHaveCoreTextNames() {
        #expect(AttributeScopes.CoreTextAttributes.TextAlignmentAttribute.name == "CoreText.TextAlignment")
        #expect(AttributeScopes.CoreTextAttributes.LineHeightAttribute.runBoundaries == .paragraph)
        #expect(AttributedString.TextAlignment.allCases == [.left, .center, .right])
        #expect(AttributedString.LineHeight.multiple(factor: 1.5) != .normal)
        let data = try? JSONEncoder().encode(AttributedString.LineHeight.exact(points: 20))
        #expect(data.flatMap { try? JSONDecoder().decode(AttributedString.LineHeight.self, from: $0) } == .exact(points: 20))
    }
}
}

@Suite struct AdaptiveImageGlyphValueTests {
    @Test func glyphsKeepTheirDataAndRoundTrip() throws {
        let glyph = AttributedString.AdaptiveImageGlyph(imageContent: Data([1, 2, 3]))
        #expect(glyph.imageContent == Data([1, 2, 3]))
        #expect(glyph.contentIdentifier == AttributedString.AdaptiveImageGlyph(imageContent: Data([1, 2, 3])).contentIdentifier)
        #expect(glyph.contentIdentifier != AttributedString.AdaptiveImageGlyph(imageContent: Data([3, 2, 1])).contentIdentifier)
        #expect(glyph.contentDescription.isEmpty)
        let decoded = try JSONDecoder().decode(AttributedString.AdaptiveImageGlyph.self, from: JSONEncoder().encode(glyph))
        #expect(decoded == glyph)
    }
}
