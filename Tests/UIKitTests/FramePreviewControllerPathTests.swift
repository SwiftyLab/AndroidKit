import AVFoundation
import Foundation
import Rasterizer
import Testing
import UIKitPlatform
@testable import UIKit

extension SharedStateTests {
    @MainActor @Suite struct FramePreviewControllerPathTests {
        @Test func aRemoteFrameCanBeCompositedBeforeItsAssetDescriptionIsAvailable() async throws {
            let original = Platforms.current
            let priorAssets = MediaAssetServicesOverride.assets
            let platform = HeadlessPlatform(fontDirectories: ["build/fonts"])
            platform.imageDecoder = { bytes in
                guard bytes.count == 2 else { return nil }
                let width = Int(bytes[0]), height = Int(bytes[1])
                return Bitmap(width: width, height: height, pixels: Array(repeating: 255, count: width * height * 4))
            }
            let assets = FakeAssets()
            Platforms.current = platform
            MediaAssetServicesOverride.assets = assets
            defer {
                Platforms.current = original
                MediaAssetServicesOverride.assets = priorAssets
            }

            let url = try #require(URL(string: "https://example.org/preview.mp4"))
            let asset = AVURLAsset(url: url)
            let composition = AVMutableVideoComposition()
            composition.frameDuration = CMTime(value: 1, timescale: 30)
            composition.renderSize = CGSize(width: 32, height: 18)
            let generator = AVAssetImageGenerator(asset: asset)
            generator.videoComposition = composition
            generator.maximumSize = CGSize(width: 16, height: 16)
            let frame = try await generator.image(at: CMTime(value: 125, timescale: 100))
            #expect(frame.image.width == 16 && frame.image.height == 9)
            #expect(abs(frame.actualTime.seconds - 1.2) < 0.00001)
            let request = try #require(assets.frames.value.first)
            #expect(request.url == url.absoluteString && request.seconds == 1.25)
            #expect(request.maxWidth == 0 && request.maxHeight == 0)

            let session = try #require(AVAssetExportSession(asset: asset, presetName: AVAssetExportPresetPassthrough))
            let output = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".mp4")
            defer { try? FileManager.default.removeItem(at: output) }
            do {
                try await session.export(to: output, as: .mp4)
                Issue.record("Export accepted an asset without a track description")
            } catch AVError.fileFormatNotRecognized {
                #expect(session.status == .failed)
                #expect(assets.remuxes.value.isEmpty)
                #expect(!FileManager.default.fileExists(atPath: output.path))
            }
        }
    }
}
