import Foundation
import Rasterizer
import Testing
import UIKitPlatform
@testable import UIKit

/// Text, images and drawing off the main thread, as iOS allows. Each test blocks the main actor until its threads
/// are done.

private let hasFonts = ["build/fonts/Roboto-Regular.ttf", "build/fonts/NotoColorEmoji.ttf"]
    .allSatisfy { FileManager.default.fileExists(atPath: $0) }

private final class Crew<T>: @unchecked Sendable {
    let gate = NSCondition()
    var waiting = 0
    var results: [Int: T] = [:]
    let body: (Int) -> T
    init(_ body: @escaping (Int) -> T) { self.body = body }
}

/// Runs `body` on `count` threads that start together, with `main` on this one meanwhile; returns what each made.
@MainActor private func onThreads<T>(_ count: Int, main: @MainActor () -> Void = {}, _ body: @escaping (Int) -> T) -> [T] {
    let crew = Crew(body), group = DispatchGroup()
    for i in 0..<count {
        group.enter()
        let thread = Thread {
            crew.gate.lock()
            crew.waiting += 1
            if crew.waiting == count { crew.gate.broadcast() }
            while crew.waiting < count { crew.gate.wait() }
            crew.gate.unlock()
            let result = crew.body(i)
            crew.gate.lock()
            crew.results[i] = result
            crew.gate.unlock()
            group.leave()
        }
        thread.stackSize = 4 << 20
        thread.start()
    }
    main()
    group.wait()
    return (0..<count).map { crew.results[$0]! }
}

extension SharedStateTests {
@MainActor @Suite(.serialized) struct BackgroundDrawingTests {
    /// Runs `body` with a platform that has the test fonts, and puts the previous one back.
    private func withPlatform(_ body: @MainActor (HeadlessPlatform) throws -> Void) rethrows {
        let saved = Platforms.current, savedFonts = _Fonts._collection
        let platform = HeadlessPlatform(fontDirectories: ["build/fonts"])
        Platforms.current = platform
        _Fonts._collection = nil
        defer { Platforms.current = saved; _Fonts._collection = savedFonts }
        try body(platform)
    }

    private nonisolated static func pixels(_ image: UIImage) -> [UInt8] { image.cgImage?.bitmap.pixels ?? [] }

    /// A picture with text in a few fonts and colors, emoji, a path, a symbol and measured boxes.
    private nonisolated static func picture(_ i: Int, font shared: UIFont, text: NSAttributedString) -> [UInt8] {
        let format = UIGraphicsImageRendererFormat()
        format.scale = CGFloat(1 + i % 3)
        let image = UIGraphicsImageRenderer(size: CGSize(width: 120, height: 90), format: format).image { context in
            UIColor(hue: CGFloat(i) / 8, saturation: 0.4, brightness: 1, alpha: 1).setFill()
            context.fill(CGRect(x: 0, y: 0, width: 120, height: 90))
            let font = UIFont.systemFont(ofSize: CGFloat(11 + i), weight: i % 2 == 0 ? .bold : .light)
            let string = "Row \(i) \u{1F600}" as NSString
            string.draw(at: CGPoint(x: 4, y: 2), withAttributes: [.font: font, .foregroundColor: UIColor.label])
            let size = string.size(withAttributes: [.font: font])
            UIColor.systemRed.setStroke()
            UIBezierPath(roundedRect: CGRect(x: 4, y: 2, width: size.width, height: size.height), cornerRadius: 4).stroke()
            ("shared \(i)" as NSString).draw(at: CGPoint(x: 4, y: 30), withAttributes: [.font: shared])
            text.draw(in: CGRect(x: 4, y: 50, width: 112, height: 40))
            UIImage(systemName: "star.fill")?.draw(in: CGRect(x: 96, y: 2, width: 16 + CGFloat(i % 4), height: 16))
        }
        return pixels(image)
    }

    @Test(.enabled(if: hasFonts))
    func stringsDrawOnManyThreadsWhileMainLaysOutText() {
        withPlatform { _ in
            func inputs() -> (UIFont, NSAttributedString) {
                let text = NSMutableAttributedString(string: "One string, ", attributes: [.font: UIFont.systemFont(ofSize: 12)])
                text.append(NSAttributedString(string: "every thread", attributes: [.font: UIFont.boldSystemFont(ofSize: 13), .foregroundColor: UIColor.systemBlue]))
                text.append(NSAttributedString(string: " \u{1F680} done", attributes: [.font: UIFont.italicSystemFont(ofSize: 12), .underlineStyle: 1]))
                return (UIFont.preferredFont(forTextStyle: .headline), text)
            }
            let (font, text) = inputs()
            let expected = (0..<8).map { Self.picture($0, font: font, text: text) }
            #expect(Set(expected).count == 8)
            @MainActor func label() -> CGSize {
                let label = UILabel()
                label.numberOfLines = 0
                label.font = .systemFont(ofSize: 15)
                label.text = "The main thread measures labels meanwhile \u{1F44B}, with words enough to wrap."
                return label.sizeThatFits(CGSize(width: 150, height: 1000))
            }
            let expectedSize = label()
            for _ in 0..<10 {
                // New fonts and strings, and cold caches, each round.
                _Fonts._collection = nil
                let (font, text) = inputs()
                var sizes: [CGSize] = []
                let made = onThreads(8, main: { for _ in 0..<15 { sizes.append(label()) } }) { i in
                    (0..<3).map { _ in Self.picture(i, font: font, text: text) }
                }
                #expect(sizes.allSatisfy { $0 == expectedSize })
                for i in 0..<8 { #expect(made[i].allSatisfy { $0 == expected[i] }, "thread \(i)") }
            }
        }
    }

    /// Foundation can't read one attributed string on two threads at once, so UIKit has to take turns: measuring and
    /// drawing a string, plain and with tabs (TextKit lays those out), while the main thread shows it.
    @Test func oneAttributedStringIsMeasuredOnManyThreadsWhileMainShowsIt() {
        for separator in [" ", "\t"] {
            let text = NSMutableAttributedString(string: "")
            for i in 0..<12 {
                text.append(NSAttributedString(string: "run\(i)" + separator, attributes: [.font: UIFont.systemFont(ofSize: CGFloat(10 + i)), .kern: i]))
            }
            let limit = CGSize(width: 160, height: 1000)
            func measure() -> [CGRect] {
                [text.boundingRect(with: limit, options: .usesLineFragmentOrigin, context: nil), CGRect(origin: .zero, size: text.size())]
            }
            let expected = measure()
            #expect(expected[0].height > expected[1].height)
            @MainActor func label() -> CGSize {
                let label = UILabel()
                label.numberOfLines = 0
                label.attributedText = text
                return label.sizeThatFits(limit)
            }
            let expectedSize = label()
            let view = UITextView()
            var shown = true
            let made = onThreads(8, main: {
                for _ in 0..<200 {
                    view.attributedText = text
                    shown = shown && label() == expectedSize && view.textStorage.length == text.length
                }
            }) { _ in (0..<500).allSatisfy { _ in measure() == expected } }
            #expect(shown)
            #expect(made == Array(repeating: true, count: 8))
        }
    }

    /// Every way UIKit takes an app's string: threads make their own TextKit 1 and 2 objects from a shared one.
    @Test(arguments: SharedStringUse.allCases)
    func oneAttributedStringFillsEveryThreadsTextObjects(_ use: SharedStringUse) {
        let text = NSMutableAttributedString(string: "")
        for i in 0..<12 { text.append(NSAttributedString(string: "run\(i) ", attributes: [.kern: i, .font: UIFont.systemFont(ofSize: CGFloat(10 + i))])) }
        let shared = NSAttributedString(attributedString: text)
        let expected = use.read(shared)
        #expect(expected.count == 12)
        #expect(onThreads(8) { _ in (0..<1500).allSatisfy { _ in use.read(shared) == expected } } == Array(repeating: true, count: 8))
    }

    enum SharedStringUse: CaseIterable {
        case storageInit, storageAppend, storageInsert, storageReplace, storageSet, paragraph, lineFragment, listElement, formatting

        /// The kern of each run of what's made from `text`, or as many of them as it keeps.
        func read(_ text: NSAttributedString) -> [Int] {
            func kerns(_ made: NSAttributedString) -> [Int] {
                var found: [Int] = []
                made.enumerateAttribute(.kern, in: NSRange(location: 0, length: made.length)) { value, _, _ in if let k = value as? Int { found.append(k) } }
                return found
            }
            func storage(_ fill: (NSTextStorage) -> Void) -> [Int] {
                let storage = NSTextStorage(string: "")
                fill(storage)
                return kerns(storage)
            }
            let range = NSRange(location: 0, length: text.length)
            switch self {
            case .storageInit: return kerns(NSTextStorage(attributedString: text))
            case .storageAppend: return storage { $0.append(text) }
            case .storageInsert: return storage { $0.insert(text, at: 0) }
            case .storageReplace: return storage { $0.replaceCharacters(in: NSRange(location: 0, length: 0), with: text) }
            case .storageSet: return storage { $0.setAttributedString(text) }
            case .paragraph: return kerns(NSTextParagraph(attributedString: text).attributedString)
            case .lineFragment: return kerns(NSTextLineFragment(attributedString: text, range: range).attributedString)
            case .listElement:
                let list = NSTextList(markerFormat: .disc, options: 0)
                return kerns(NSTextListElement(contents: text, markerAttributes: [:], textList: list, children: nil).contents!)
            case .formatting:
                _ = UITextFormattingViewController.FormattingDescriptor(string: text, range: range)
                return Array(0..<12)
            }
        }
    }

    /// Replacing an image's asset frees the old one without a lock held: an app's subclass may use images in `deinit`.
    @Test func freeingAnAssetCanUseAnotherImagesAsset() {
        final class Asset: UIImageAsset {
            let other = UIImage()
            let freed: DispatchSemaphore
            init(_ freed: DispatchSemaphore) { self.freed = freed; super.init() }
            required init?(coder: NSCoder) { nil }
            deinit { if other.imageAsset != nil { freed.signal() } }
        }
        let freed = DispatchSemaphore(value: 0)
        // On a thread of its own, so a deadlock fails the test rather than hanging it.
        Thread {
            let image = UIImage()
            image._asset = Asset(freed)
            image._asset = nil
        }.start()
        #expect(freed.wait(timeout: .now() + 10) == .success)
    }

    /// The rest of what drawing code uses: text with attachments, lists, shadows and dynamic colors; tinted, resized and
    /// encoded images; clips, gradients and PDFs. The main thread uses the same objects and changes the screen's traits.
    @Test(.enabled(if: hasFonts))
    func everyKindOfDrawingMatchesOneThreads() {
        withPlatform { platform in
            platform.imageDecoder = { Bitmap(width: Int($0[0]), height: 6, pixels: [UInt8](repeating: 200, count: Int($0[0]) * 24)) }
            let savedTraits = UIScreen._mainTraits
            defer { UIScreen._mainTraits = savedTraits }
            struct Shared {
                let text: NSAttributedString
                let image: UIImage, path: UIBezierPath, color: UIColor
            }
            func shared() -> Shared {
                let attachment = NSTextAttachment()
                attachment.contents = Data([9])
                let list = NSMutableParagraphStyle()
                list.textLists = [NSTextList(markerFormat: .decimal, options: 0)]
                let shadow = NSShadow()
                shadow.shadowOffset = CGSize(width: 1, height: 1)
                shadow.shadowBlurRadius = 2
                let text = NSMutableAttributedString(string: "a ", attributes: [.font: UIFont.preferredFont(forTextStyle: .body)])
                text.append(NSAttributedString(attachment: attachment))
                text.append(NSAttributedString(string: "\nitem\n", attributes: [.paragraphStyle: list, .foregroundColor: UIColor.secondaryLabel]))
                text.append(NSAttributedString(string: "shadow \u{1F389}", attributes: [.shadow: shadow, .font: UIFont.monospacedSystemFont(ofSize: 11, weight: .bold)]))
                return Shared(text: text, image: UIImage(data: Data([14]))!, path: UIBezierPath(ovalIn: CGRect(x: 2, y: 2, width: 90, height: 60)),
                              color: UIColor { $0.userInterfaceStyle == .dark ? .systemYellow : .systemGreen })
            }
            @Sendable func draw(_ s: Shared, _ i: Int) {
                let context = UIGraphicsGetCurrentContext()!
                context.saveGState()
                s.path.addClip()
                s.color.setFill()
                s.path.fill()
                context.restoreGState()
                s.text.draw(with: CGRect(x: 2, y: 2, width: 90, height: 90), options: .usesLineFragmentOrigin, context: nil)
                s.image.withTintColor(s.color, renderingMode: .alwaysOriginal).draw(in: CGRect(x: 50, y: 4, width: 20 + i, height: 12))
                s.image.resizableImage(withCapInsets: UIEdgeInsets(top: 1, left: 1, bottom: 1, right: 1)).draw(in: CGRect(x: 4, y: 70, width: 30, height: 9))
                UIImage(systemName: "bell", withConfiguration: UIImage.SymbolConfiguration(pointSize: CGFloat(12 + i % 3), weight: .bold))?
                    .withTintColor(.systemPurple).draw(at: CGPoint(x: 70, y: 70))
            }
            @Sendable func work(_ s: Shared, _ i: Int) -> [[UInt8]] {
                let style: UIUserInterfaceStyle = i % 2 == 0 ? .dark : .light
                var made: [[UInt8]] = []
                UITraitCollection(traitsFrom: [savedTraits, UITraitCollection(userInterfaceStyle: style)]).performAsCurrent {
                    let format = UIGraphicsImageRendererFormat()
                    format.scale = 2
                    let image = UIGraphicsImageRenderer(size: CGSize(width: 100, height: 100), format: format).image { _ in draw(s, i) }
                    made.append(Self.pixels(image))
                    made.append(image.preparingThumbnail(of: CGSize(width: 20, height: 20)).map(Self.pixels) ?? [])
                    made.append([UInt8](image.pngData() ?? Data()))
                    var pdf = UIGraphicsPDFRenderer(bounds: CGRect(x: 0, y: 0, width: 100, height: 100)).pdfData { $0.beginPage(); draw(s, i) }
                    if let date = pdf.range(of: Data("/CreationDate (D:".utf8)) { pdf.resetBytes(in: date.upperBound..<date.upperBound + 14) }
                    made.append([UInt8](pdf))
                }
                return made
            }
            let alone = shared()
            let expected = (0..<8).map { work(alone, $0) }
            #expect(expected.allSatisfy { $0.allSatisfy { !$0.isEmpty } } && expected[0][0] != expected[1][0])
            for _ in 0..<4 {
                _Fonts._collection = nil
                let s = shared()
                let made = onThreads(8, main: {
                    for n in 0..<20 {
                        UIScreen._mainTraits = UITraitCollection(traitsFrom: [savedTraits, UITraitCollection(userInterfaceStyle: n % 2 == 0 ? .dark : .light)])
                        let view = UITextView(frame: CGRect(x: 0, y: 0, width: 90, height: 90)), button = UIButton(type: .system)
                        view.attributedText = s.text
                        view.backgroundColor = s.color
                        button.setAttributedTitle(s.text, for: .normal)
                        button.setImage(s.image, for: .normal)
                        view.addSubview(button)
                        view.layoutIfNeeded()
                        _ = button.intrinsicContentSize
                    }
                }) { i in (0..<3).map { _ in work(s, i) } }
                for i in 0..<8 { for (n, part) in ["image", "thumbnail", "png", "pdf"].enumerated() {
                    #expect(made[i].allSatisfy { $0[n] == expected[i][n] }, "\(part) on thread \(i)")
                } }
            }
        }
    }

    @Test(.enabled(if: hasFonts))
    func eachThreadCanLayOutItsOwnTextKitObjects() {
        withPlatform { _ in
            @Sendable func layout(_ i: Int) -> [CGRect] {
                let storage = NSTextStorage(string: "Paragraph \(i)\n\tindented \u{1F600}\nand a longer one that wraps around",
                                            attributes: [.font: UIFont.systemFont(ofSize: CGFloat(12 + i))])
                let manager = NSLayoutManager(), container = NSTextContainer(size: CGSize(width: 140, height: 1000))
                manager.addTextContainer(container)
                storage.addLayoutManager(manager)
                manager.ensureLayout(for: container)
                return [manager.usedRect(for: container)] + (0..<storage.length).map {
                    manager.boundingRect(forGlyphRange: NSRange(location: $0, length: 1), in: container)
                }
            }
            let expected = (0..<8).map(layout)
            for _ in 0..<10 {
                _Fonts._collection = nil
                #expect(onThreads(8) { layout($0) } == expected)
            }
        }
    }

    @Test(.enabled(if: hasFonts))
    func threadsThatUseFontsFirstShareOneCollectionAndFace() {
        withPlatform { _ in
            for _ in 0..<20 {
                _Fonts._collection = nil
                let font = UIFont.systemFont(ofSize: 17)
                let made = onThreads(8) { _ in (_Fonts.collection, font._face, font.lineHeight) }
                #expect(made.allSatisfy { $0.0 === made[0].0 && $0.1 === made[0].1 && $0.2 == made[0].2 })
                #expect(made[0].1 != nil)
            }
        }
    }

    /// Two threads inside their own contexts at the same moment: drawing goes to each one's own.
    @Test func everyThreadHasItsOwnContextStack() {
        #expect(UIGraphicsGetCurrentContext() == nil)
        UIGraphicsBeginImageContextWithOptions(CGSize(width: 2, height: 2), false, 1)
        let mine = UIGraphicsGetCurrentContext()
        let other = onThreads(1) { _ -> (sawMain: Bool, image: UIImage?) in
            let sawMain = UIGraphicsGetCurrentContext() != nil
            UIGraphicsBeginImageContextWithOptions(CGSize(width: 3, height: 3), false, 1)
            UIColor.red.setFill()
            UIRectFill(CGRect(x: 0, y: 0, width: 3, height: 3))
            // Left on its stack: the next check is that main doesn't see it.
            return (sawMain, UIGraphicsGetImageFromCurrentImageContext())
        }[0]
        #expect(!other.sawMain)
        #expect(UIGraphicsGetCurrentContext() === mine)
        UIColor.blue.setFill()
        UIRectFill(CGRect(x: 0, y: 0, width: 2, height: 2))
        let image = UIGraphicsGetImageFromCurrentImageContext()
        UIGraphicsEndImageContext()
        #expect(UIGraphicsGetCurrentContext() == nil)
        #expect(image.map(Self.pixels) == [[UInt8]](repeating: [0, 0, 255, 255], count: 4).flatMap { $0 })
        #expect(other.image.map(Self.pixels) == [[UInt8]](repeating: [255, 0, 0, 255], count: 9).flatMap { $0 })
    }

    @Test func everyThreadHasItsOwnPDFContext() {
        let mine = NSMutableData()
        UIGraphicsBeginPDFContextToData(mine, CGRect(x: 0, y: 0, width: 100, height: 100), nil)
        let seen = onThreads(1) { _ in UIGraphicsGetPDFContextBounds() }
        #expect(seen == [.zero])
        #expect(UIGraphicsGetPDFContextBounds().width == 100)
        UIGraphicsBeginPDFPage()
        UIGraphicsEndPDFContext()
        #expect(mine.length > 0)
    }

    @Test func currentTraitsAreTheThreadsOwn() {
        let dark = UITraitCollection(userInterfaceStyle: .dark), light = UITraitCollection(userInterfaceStyle: .light)
        let color = UIColor { $0.userInterfaceStyle == .dark ? .white : .black }
        dark.performAsCurrent {
            #expect(color._components.r == 1)
            let other = onThreads(1) { _ -> (UIUserInterfaceStyle, CGFloat) in
                let style = UITraitCollection.current.userInterfaceStyle
                UITraitCollection.current = light
                return (style, color._components.r)
            }[0]
            // It started with the screen's traits, not this thread's, and what it set stayed there.
            #expect(other.0 == UIScreen._mainTraits.userInterfaceStyle && other.1 == 0)
            #expect(UITraitCollection.current === dark && color._components.r == 1)
        }
    }

    /// TextKit asks its delegates while laying out on any thread, as the main thread asks its own.
    @Test func optionalRequirementsAreProbedPerThread() {
        let answer = _OptionalRequirement.probe { () -> Int in
            let other = onThreads(1) { _ -> (Bool, Int?) in
                let inside = _OptionalRequirement.probing
                return (inside, _OptionalRequirement.probe { _optionalRequirementDefault("absent") as Int })
            }[0]
            #expect(!other.0 && other.1 == nil)
            return 7
        }
        #expect(answer == 7)
    }

    @Test func namedImagesAndSymbolsLoadOnManyThreads() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("threads-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        // A file holds its image's width; the decoder makes that many pixels.
        for i in 0..<24 { try Data([UInt8(i + 1)]).write(to: folder.appendingPathComponent("t\(i).png")) }
        let saved = Platforms.current
        defer { Platforms.current = saved }
        for round in 0..<12 {
            let platform = HeadlessPlatform(assetDirectory: folder.deletingLastPathComponent().path)
            platform.imageDecoder = { Bitmap(width: Int($0[0]), height: 1) }
            Platforms.current = platform
            _ImageAssets.caches.value = .init()
            let size = CGFloat(20 + round)
            let made = onThreads(8) { i in
                (0..<24).map { n -> (Int?, CGImage?, Int?) in
                    let name = "\(folder.lastPathComponent)/t\((n + i) % 24)"
                    let image = UIImage(named: name)
                    let symbol = UIImage(systemName: "heart", withConfiguration: UIImage.SymbolConfiguration(pointSize: size + CGFloat(n % 3)))
                    _ = UIImage(systemName: "no.such.symbol.\(n)")
                    return (image?.cgImage?.width, image?.cgImage, symbol?.cgImage?.width)
                }
            }
            for i in 0..<8 {
                for n in 0..<24 {
                    #expect(made[i][n].0 == (n + i) % 24 + 1 && made[i][n].2 != nil)
                    // Everyone gets the cached image, so equal images compare equal.
                    #expect(made[i][n].1 === made[0][(n + i) % 24].1)
                }
            }
            #expect(platform.logs.count == 24)
        }
    }

    @Test func oneImageWithVariantsDrawsOnManyThreads() {
        func solid(_ color: UIColor) -> UIImage {
            let format = UIGraphicsImageRendererFormat()
            format.scale = 1
            return UIGraphicsImageRenderer(size: CGSize(width: 2, height: 2), format: format).image { color.setFill(); $0.fill(CGRect(x: 0, y: 0, width: 2, height: 2)) }
        }
        for _ in 0..<50 {
            let image = solid(.red)
            let made = onThreads(8) { i -> (UIImageAsset?, [UInt8]) in
                let asset = image.imageAsset
                let format = UIGraphicsImageRendererFormat()
                format.scale = 1
                return (asset, Self.pixels(UIGraphicsImageRenderer(size: CGSize(width: 2, height: 2), format: format).image { _ in image.draw(at: .zero) }))
            }
            #expect(made.allSatisfy { $0.0 != nil && $0.0 === made[0].0 && $0.1 == made[0].1 })
            #expect(made[0].1.prefix(4) == [255, 0, 0, 255])
        }
    }
}
}
