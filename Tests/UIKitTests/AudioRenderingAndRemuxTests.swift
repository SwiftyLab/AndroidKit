@testable import AVFoundation
import CoreMedia
import Dispatch
import Foundation
import Testing
import UIKitPlatform

extension SharedStateTests {
    @MainActor @Suite struct AudioRenderingAndRemuxTests {
        @Test func silentMixerProducesOutputWithoutUsingTheInputNode() throws {
            let engine = AVAudioEngine()
            let mixer = engine.mainMixerNode
            // Inspect the detached input before starting. It has no taps or outgoing connections.
            let input = engine.inputNode
            try #require(engine.outputConnectionPoints(for: input, outputBus: 0).isEmpty)
            let rendered = DispatchSemaphore(value: 0)
            mixer.installTap(onBus: 0, bufferSize: 128, format: nil) { @Sendable buffer, time in
                guard buffer.frameLength == 128, time.isSampleTimeValid,
                      let samples = buffer.floatChannelData else { return }
                let values = UnsafeBufferPointer(start: samples[0], count: 128)
                if values.allSatisfy({ $0 == 0 }) { rendered.signal() }
            }
            defer {
                engine.pause()
                mixer.removeTap(onBus: 0)
                engine.stop()
            }
            try engine.start()
            #expect(engine.isRunning)
            #expect(rendered.wait(timeout: .now() + 5) == .success)
            #expect(mixer.lastRenderTime != nil)
        }

        @Test func presetsDoNotLeakDriveOrQuantizationIntoLaterEffects() {
            let neutral = AVAudioUnitDistortionPreset.Character()
            #expect(neutral.drive == 0 && neutral.bits == 0)
            let crushed = AVAudioUnitDistortionPreset.drumsBitBrush._character
            let held = AVAudioUnitDistortionPreset.multiDecimated1._character
            let echo = AVAudioUnitDistortionPreset.multiEcho1._character
            #expect(crushed.bits == 6 && crushed.drive == 6)
            #expect(held.decimation == 2 && held.bits == 0 && held.drive == 0)
            #expect(echo.drive == 0 && echo.bits == 0 && echo.decimation == 1)
            #expect(echo.echo == 0.25 && echo.echoFeedback == 0.5)
        }

        @Test func localRemuxPublishesPendingWaitingAndProgressBeforeCompletion() async throws {
            let source = try MP4Builder.write(MP4Builder.movie())
            let destination = source.deletingLastPathComponent().appendingPathComponent(UUID().uuidString + ".mp4")
            let saved = MediaAssetServicesOverride.assets
            MediaAssetServicesOverride.assets = FakeAssets()
            defer {
                MediaAssetServicesOverride.assets = saved
                try? FileManager.default.removeItem(at: source)
                try? FileManager.default.removeItem(at: destination)
            }
            let asset = AVURLAsset(url: source)
            let export = try #require(AVAssetExportSession(asset: asset, presetName: AVAssetExportPresetPassthrough))
            let stream = export.states(updateInterval: 0.01)
            try await export.export(to: destination, as: .mp4)
            var events: [String] = []
            for await state in stream {
                switch state {
                case .pending: events.append("pending")
                case .waiting: events.append("waiting")
                case .exporting(let progress):
                    #expect(progress.totalUnitCount == 1000)
                    #expect(progress.completedUnitCount >= 500 && progress.completedUnitCount <= 1000)
                    events.append("exporting")
                }
            }
            #expect(Array(events.prefix(3)) == ["pending", "waiting", "exporting"])
            let original = try Data(contentsOf: source)
            #expect(try Data(contentsOf: destination) == original)
        }
    }
}
