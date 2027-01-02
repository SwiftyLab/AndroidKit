import Foundation
import Rasterizer
import Testing
@testable import UIKit
import UIKitPlatform

extension SharedStateTests {
    @MainActor @Suite(.serialized) struct AssetCatalogVariantTests {
        @Test func missingAndMalformedScaleMetadataKeepTheVariantsAtTheirPixelDimensions() throws {
            let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
            defer { try? FileManager.default.removeItem(at: root) }
            func write(_ path: String, _ text: String) throws {
                let file = root.appendingPathComponent(path)
                try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
                try Data(text.utf8).write(to: file)
            }
            try write("xcassets.txt", "Artwork.xcassets\n")
            let saved = Platforms.current
            let platform = HeadlessPlatform(assetDirectory: root.path)
            platform.imageDecoder = { bytes in
                guard let size = Int(String(decoding: bytes, as: UTF8.self)) else { return nil }
                return Bitmap(width: size, height: size + 1)
            }
            Platforms.current = platform
            defer { Platforms.current = saved }
            let dark = UITraitCollection(userInterfaceStyle: .dark)
            for metadata in ["", #""scale":"unknown","#] {
                let name = UUID().uuidString
                let folder = "Artwork.xcassets/\(name).imageset"
                try write("\(folder)/day", "13")
                try write("\(folder)/night", "17")
                try write("\(folder)/Contents.json", """
                {"images":[
                    {\(metadata)"filename":"day"},
                    {\(metadata)"filename":"night","appearances":[{"appearance":"luminosity","value":"dark"}]}
                ]}
                """)
                let day = try #require(UIImage(named: name))
                let night = try #require(day.imageAsset?.image(with: dark))
                #expect(day.scale == 1 && day.size == CGSize(width: 13, height: 14))
                #expect(night.scale == 1 && night.size == CGSize(width: 17, height: 18))
            }
            let colorName = UUID().uuidString
            try write("Artwork.xcassets/\(colorName).colorset/Contents.json", """
            {"colors":[{"color":{"color-space":"srgb","components":{"red":"0xff","green":"0","blue":"0"}}}]}
            """)
            let color = try #require(UIColor(named: colorName))
            #expect(color.resolvedColor(with: dark) == UIColor(red: 1, green: 0, blue: 0, alpha: 1))
        }
    }
}

extension SharedStateTests.AssetCatalogVariantTests {
    @Test func defaultCatalogInfersDataTypesAndSkipsMissingVariantsWithoutAManifest() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let saved = Platforms.current
        let platform = HeadlessPlatform(assetDirectory: root.path)
        Platforms.current = platform
        defer { Platforms.current = saved }
        for (ext, type) in [("JSON", "public.json"), ("jpg", "public.jpeg"), ("zip", "public.zip-archive"), ("bin", "public.data")] {
            let name = "Stop-" + ext
            let folder = root.appendingPathComponent("Assets.xcassets/\(name).dataset")
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let index = """
            {"data":[{"filename":"missing.\(ext)"},{"filename":"route.\(ext)"}]}
            """
            try Data(index.utf8).write(to: folder.appendingPathComponent("Contents.json"))
            let bytes = Data([1, 7, 12, 0])
            try bytes.write(to: folder.appendingPathComponent("route.\(ext)"))
            let data = try #require(NSDataAsset(name: name))
            #expect(data.typeIdentifier == type)
            #expect(data.data == bytes && data.name == name)
        }
    }
}
