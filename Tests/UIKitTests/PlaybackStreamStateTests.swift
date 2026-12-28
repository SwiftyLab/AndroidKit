@testable import AVFoundation
import Foundation
import Testing

extension SharedStateTests {
    @MainActor @Suite struct PlaybackStreamStateTests {
        @Test func formatChangesNotifyObserversOncePerNewSize() {
            let item = AVPlayerItem(url: URL(fileURLWithPath: "/sample.mov"))
            var sizes: [CGSize] = []
            let observation = item.observe(\.presentationSize, options: [.new]) { _, change in
                if let size = change.newValue { sizes.append(size) }
            }
            item._sizeChanged(width: 320, height: 180)
            item._sizeChanged(width: 320, height: 180)
            item._sizeChanged(width: 640, height: 360)
            observation.invalidate()
            item._sizeChanged(width: 0, height: 0)
            #expect(sizes == [CGSize(width: 320, height: 180), CGSize(width: 640, height: 360)])
            #expect(item.presentationSize == .zero)
        }

        @Test func outputStreamCanPauseBeforeAndAfterStarting() throws {
            // The emulator provides an output device even when host audio is muted.
            let stream = try #require(_AudioStream(input: false, sampleRate: nil, channels: 1) { samples, frames in
                samples.update(repeating: 0, count: frames)
            })
            defer { stream.stop() }
            #expect(stream.latency >= 0 && stream.sampleRate > 0 && !stream.isInput)
            stream.pause()
            #expect(!stream.isRunning)
            try #require(stream.start())
            #expect(stream.isRunning)
            stream.pause()
            #expect(!stream.isRunning)
        }

        @Test func segmentNumbersProduceBigEndianInitializationVectors() {
            let iv = _AssetDownloadPackage.sequenceIV(0x010203)
            #expect(iv == Data(repeating: 0, count: 13) + Data([1, 2, 3]))
            #expect(_AssetDownloadPackage.sequenceIV(0) == Data(repeating: 0, count: 16))
        }
    }
}
