import Foundation
import Rasterizer
import Testing
@testable import UIKit
import UIKitPlatform

extension SharedStateTests {
    @Suite(.serialized) @MainActor struct CatalogListEdgeTests {
        @Test func listBadgeResolvesCatalogVariantsAndResizesEachAnimationFrame() throws {
            let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
            defer { try? FileManager.default.removeItem(at: directory) }
            func write(_ path: String, _ value: String) throws {
                let url = directory.appendingPathComponent(path)
                try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
                try Data(value.utf8).write(to: url)
            }

            let name = "Badge" + UUID().uuidString
            try write("xcassets.txt", "Icons.xcassets\n")
            let folder = "Icons.xcassets/\(name)0.imageset"
            try write("\(folder)/Contents.json", """
            {"images":[
                {"filename":"day","scale":"1x"},
                {"filename":"night","scale":"1x","appearances":[{"appearance":"luminosity","value":"dark"}]},
                {"filename":"night2","scale":"2x","appearances":[{"appearance":"luminosity","value":"dark"}]}
            ],"properties":{"template-rendering-intent":"template"}}
            """)
            try write("\(folder)/day", "8")
            try write("\(folder)/night", "12")
            try write("\(folder)/night2", "24")
            try write("\(name)1.png", "8")
            try write("Icons.xcassets/\(name).colorset/Contents.json", """
            {"colors":[{"color":{"platform":"ios","reference":"systemBlueColor"},
                        "appearances":[{"appearance":"luminosity","value":"dark"}]}]}
            """)

            let saved = Platforms.current
            let platform = HeadlessPlatform(assetDirectory: directory.path)
            platform.imageDecoder = { bytes in
                guard let width = Int(String(decoding: bytes, as: UTF8.self)) else { return nil }
                return Bitmap(width: width, height: width)
            }
            Platforms.current = platform
            defer { Platforms.current = saved }
            let dark = UITraitCollection(userInterfaceStyle: .dark)
            let badge = try #require(UIImage(named: name + "0"))
            #expect(badge.size.width == 8)
            let night = try #require(badge.imageAsset?.image(with: dark))
            #expect(night.size.width == 12)
            #expect(night.renderingMode == .alwaysTemplate)
            let tint = try #require(UIColor(named: name))
            #expect(tint.resolvedColor(with: dark) == UIColor.systemBlue.resolvedColor(with: dark))

            let caps = UIEdgeInsets(top: 1, left: 2, bottom: 1, right: 2)
            let animation = try #require(UIImage.animatedResizableImageNamed(name, capInsets: caps, resizingMode: .stretch, duration: 0.5))
            let frames = try #require(animation.images)
            #expect(frames.count == 2)
            #expect(frames.allSatisfy { $0.capInsets == caps && $0.resizingMode == .stretch })
            let pixels = try #require(night.cgImage)
            let rotated = UIImage(cgImage: pixels, scale: night.scale, orientation: .right)
            #expect(rotated.pngData()?.prefix(4) == Data([137, 80, 78, 71]))
        }

        @Test func traitOverridesKeepSymbolScaleAndResolveDynamicExposure() throws {
            let dark = UITraitCollection(userInterfaceStyle: .dark)
            let light = UITraitCollection(userInterfaceStyle: .light)
            let base = UIImage.SymbolConfiguration(pointSize: 20).withTraitCollection(dark)
            let scale = UIImage.SymbolConfiguration(weight: .bold).withTraitCollection(UITraitCollection(displayScale: 2))
            let combined = base.applying(scale)
            #expect(combined.traitCollection?.userInterfaceStyle == .dark)
            let symbol = try #require(UIImage(systemName: "plus", withConfiguration: combined))
            #expect(symbol.scale == 2)
            let asset = UIImageAsset()
            asset.register(UIImage.remove, with: combined.traitCollection ?? dark)
            asset.register(symbol, with: dark)
            #expect(asset.image(with: light).size == symbol.size)
            let adaptive = UIColor(dynamicProvider: { traits in
                UIColor(red: 1, green: 0, blue: 0, alpha: 1, exposure: traits.userInterfaceStyle == .dark ? 1 : 0)
            }).withProminence(.secondary)
            let capped = adaptive.applyingContentHeadroom(1.5)
            #expect(capped.resolvedColor(with: dark).linearExposure == 1.5)
            #expect(capped.resolvedColor(with: light).linearExposure == 1)
            #expect(adaptive.standardDynamicRange.resolvedColor(with: dark).linearExposure == 1)
        }
    }
}
