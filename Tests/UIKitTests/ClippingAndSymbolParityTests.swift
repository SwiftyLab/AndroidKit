import Foundation
import Testing
import UIKitPlatform
import Compositor
import Rasterizer
@testable import QuartzCore
@testable import UIKit

extension SharedStateTests {
/// Rounded clipping of sublayers, template catalog images and the system symbols apps ask for, drawn as iOS draws
/// them.
@MainActor @Suite(.serialized) struct ClippingAndSymbolParityTests {
    let platform = HeadlessPlatform()

    init() {
        Platforms.current = platform
    }

    private func render(_ view: UIView, size: Int) throws -> Bitmap {
        let node = try #require(view.layer._renderNode(at: CACurrentMediaTime()))
        let items = DrawList.make(node, scale: 1, viewport: SIMD2(Float(size), Float(size)))
        var bitmap = Bitmap(width: size, height: size)
        SoftwareRenderer().render(items, into: &bitmap, clear: .clear)
        return bitmap
    }

    private func pixel(_ b: Bitmap, _ x: Int, _ y: Int) -> (r: Int, g: Int, b: Int, a: Int) {
        let i = (y * b.width + x) * 4
        return (Int(b.pixels[i]), Int(b.pixels[i + 1]), Int(b.pixels[i + 2]), Int(b.pixels[i + 3]))
    }

    private func solid(_ color: UIColor, _ size: CGSize) -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: size, format: format).image { context in
            color.setFill()
            context.fill(CGRect(origin: .zero, size: size))
        }
    }

    /// A card with rounded top corners that clips, and a photo across its top that clips itself (aspect fill):
    /// the photo's top corners follow the card's, its bottom corners stay square, as on iOS.
    @Test func photoAtTheTopOfARoundedCardKeepsTheCardsCorners() throws {
        let root = UIView(frame: CGRect(x: 0, y: 0, width: 100, height: 100))
        let card = UIView(frame: CGRect(x: 0, y: 0, width: 100, height: 100))
        card.backgroundColor = .blue
        card.layer.cornerRadius = 12
        card.layer.maskedCorners = [.layerMinXMinYCorner, .layerMaxXMinYCorner]
        card.clipsToBounds = true
        let photo = UIImageView(frame: CGRect(x: 0, y: 0, width: 100, height: 50))
        photo.image = solid(.red, CGSize(width: 200, height: 50))
        photo.contentMode = .scaleAspectFill
        photo.clipsToBounds = true
        card.addSubview(photo)
        root.addSubview(card)
        let bitmap = try render(root, size: 100)
        // The rounded top corners: nothing there, neither photo nor card.
        #expect(pixel(bitmap, 1, 1).a == 0)
        #expect(pixel(bitmap, 98, 1).a == 0)
        // Inside: the photo.
        #expect(pixel(bitmap, 50, 2).r > 200)
        // The photo's bottom corners are square: its own red, not the card's blue.
        #expect(pixel(bitmap, 0, 49).r > 200 && pixel(bitmap, 0, 49).b < 50)
        // The card's bottom corners aren't masked: square and blue.
        #expect(pixel(bitmap, 0, 99).b > 200 && pixel(bitmap, 0, 99).a > 200)
        #expect(pixel(bitmap, 99, 99).b > 200)
    }

    /// The same with the photo not clipping itself: the card's clip alone rounds it.
    @Test func cardClipsAPhotoThatDoesntClipItself() throws {
        let root = UIView(frame: CGRect(x: 0, y: 0, width: 100, height: 100))
        let card = UIView(frame: CGRect(x: 0, y: 0, width: 100, height: 100))
        card.backgroundColor = .blue
        card.layer.cornerRadius = 12
        card.layer.maskedCorners = [.layerMinXMinYCorner, .layerMaxXMinYCorner]
        card.clipsToBounds = true
        let photo = UIView(frame: CGRect(x: 0, y: 0, width: 100, height: 50))
        photo.backgroundColor = .red
        card.addSubview(photo)
        root.addSubview(card)
        let bitmap = try render(root, size: 100)
        #expect(pixel(bitmap, 1, 1).a == 0)
        // The bottom corners aren't masked, so the card's clip doesn't round them.
        #expect(pixel(bitmap, 0, 99).b > 200 && pixel(bitmap, 0, 99).a > 200)
    }

    @Test func clipIntersectionKeepsEachCornersRounding() {
        let card = Clip(rect: SIMD4(0, 0, 100, 100), radii: SIMD4(12, 12, 0, 0))
        // Along the top edge: the top corners are the card's.
        let top = card.intersected(Clip(rect: SIMD4(0, 0, 100, 50)))
        #expect(top.rect == SIMD4(0, 0, 100, 50))
        #expect(top.radii == SIMD4(12, 12, 0, 0))
        // Away from the corners: square.
        let inside = card.intersected(Clip(rect: SIMD4(20, 20, 80, 80)))
        #expect(inside.radii == .zero)
        // A rounded child inside keeps its own corners.
        let child = Clip(rect: SIMD4(20, 20, 80, 80), radius: 4).intersected(card)
        #expect(child.radii == SIMD4(repeating: 4))
        // Two points in from the card's corner: the corner is still in its rounding.
        let near = card.intersected(Clip(rect: SIMD4(2, 2, 98, 50)))
        #expect(near.radii == SIMD4(10, 10, 0, 0))
    }

    // MARK: Template images

    /// An image set whose Contents.json says `"template-rendering-intent": "template"` (Xcode's Render As:
    /// Template Image) loads as a template image, so an image view tints it; `original` keeps its colors.
    @Test func catalogRenderingIntentSetsTheRenderingMode() throws {
        let dir = NSTemporaryDirectory() + "uikit-template-\(UUID().uuidString)"
        let fm = FileManager.default
        defer {
            try? fm.removeItem(atPath: dir)
            platform.assetDirectory = nil
            platform.imageDecoder = nil
        }
        for (name, intent) in [("closeGlyph", "template"), ("photoArt", "original"), ("plainArt", nil)] {
            let folder = dir + "/Assets.xcassets/\(name).imageset"
            try fm.createDirectory(atPath: folder, withIntermediateDirectories: true)
            let properties = intent.map { #","properties":{"template-rendering-intent":"\#($0)"}"# } ?? ""
            try #"{"images":[{"filename":"a.png","idiom":"universal","scale":"1x"}],"info":{"author":"xcode","version":1}\#(properties)}"#
                .write(toFile: folder + "/Contents.json", atomically: true, encoding: .utf8)
            try Data([1, 2, 3]).write(to: URL(fileURLWithPath: folder + "/a.png"))
        }
        platform.assetDirectory = dir
        // A black glyph.
        platform.imageDecoder = { _ in Bitmap(width: 2, height: 2, pixels: [UInt8](repeating: 0, count: 12) + [0, 0, 0, 255]) }
        let glyph = try #require(UIImage(named: "closeGlyph"))
        #expect(glyph.renderingMode == .alwaysTemplate)
        #expect(UIImage(named: "photoArt")?.renderingMode == .alwaysOriginal)
        #expect(UIImage(named: "plainArt")?.renderingMode == .automatic)

        // In an image view tinted white, the glyph draws white.
        let view = UIImageView(frame: CGRect(x: 0, y: 0, width: 2, height: 2))
        view.image = glyph
        view.tintColor = .white
        let bitmap = try render(view, size: 2)
        let p = pixel(bitmap, 1, 1)
        #expect(p.a > 200 && p.r > 200 && p.g > 200 && p.b > 200)
    }

    // MARK: Symbols

    @Test func symbolsAppsUseAreDrawn() {
        for name in ["hammer", "hammer.fill", "giftcard", "giftcard.fill", "gift", "gift.fill", "creditcard", "creditcard.fill",
                     "hourglass", "pin", "pin.fill", "doc.on.doc", "delete.left", "chevron.right.circle", "chevron.right.circle.fill",
                     "arrow.uturn.backward", "arrow.down.left.and.arrow.up.right", "chevron.forward", "chevron.backward",
                     "x.circle", "x.circle.fill", "document.on.clipboard"] {
            let image = UIImage(systemName: name)
            #expect(image != nil, "\(name)")
            guard let cg = image?.cgImage else { continue }
            // Something is drawn.
            #expect(cg.bitmap.pixels.enumerated().contains { $0.offset % 4 == 3 && $0.element > 0 }, "\(name)")
        }
        // A filled symbol covers more than its outline.
        func coverage(_ name: String) -> Int {
            UIImage(systemName: name)?.cgImage?.bitmap.pixels.enumerated().filter { $0.offset % 4 == 3 }.reduce(0) { $0 + Int($1.element) } ?? 0
        }
        #expect(coverage("hammer.fill") > coverage("hammer"))
        #expect(coverage("giftcard.fill") > coverage("giftcard"))
    }
}
}
