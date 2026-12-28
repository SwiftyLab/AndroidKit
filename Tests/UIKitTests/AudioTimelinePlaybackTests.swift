@testable import AVFoundation
import CoreMedia
import Dispatch
import Foundation
import Testing

extension SharedStateTests {
    @MainActor @Suite struct AudioTimelinePlaybackTests {
        @Test func seekingWhilePausedNotifiesObserversEvenWithinOnePeriodicInterval() async throws {
            let timeline = AVSampleBufferRenderSynchronizer()
            timeline.setRate(0, time: .zero)
            let first = CMTime(value: 1, timescale: 4)
            let second = CMTime(value: 1, timescale: 2)
            @MainActor final class Events {
                var times: [Double] = []
                var crossings = 0
            }
            let events = Events()
            let periodic = timeline.addPeriodicTimeObserver(forInterval: CMTime(value: 10, timescale: 1), queue: nil) { time in
                MainActor.assumeIsolated { events.times.append(time.seconds) }
            }
            let boundary = timeline.addBoundaryTimeObserver(forTimes: [NSValue(time: first)], queue: nil) {
                MainActor.assumeIsolated { events.crossings += 1 }
            }
            defer {
                timeline.removeTimeObserver(periodic)
                timeline.removeTimeObserver(boundary)
            }
            // Wait for the initial callback before moving the paused clock past the boundary.
            for _ in 0..<500 where events.times.isEmpty { try await Task.sleep(for: .milliseconds(10)) }
            try #require(events.times == [0])
            timeline.setRate(0, time: second)
            for _ in 0..<500 where events.times.count < 2 || events.crossings == 0 {
                try await Task.sleep(for: .milliseconds(10))
            }
            #expect(events.times == [0, 0.5])
            #expect(events.crossings == 1)
            #expect(timeline.rate == 0)
        }

        private func silence(at time: CMTime) throws -> CMSampleBuffer {
            let format = try #require(AVAudioFormat(commonFormat: .pcmFormatInt16, sampleRate: 48000,
                                                    channels: 1, interleaved: true))
            let block = try CMBlockBuffer(length: 48000)
            try Data(repeating: 0, count: 48000).withUnsafeBytes { try block.replaceDataBytes(with: $0) }
            return try CMSampleBuffer(dataBuffer: block, formatDescription: format.formatDescription, numSamples: 24000,
                                      presentationTimeStamp: time, packetDescriptions: [])
        }

        @Test func seekingPastTheLastAudioBufferRequestsFreshSamples() throws {
            let timeline = AVSampleBufferRenderSynchronizer()
            let renderer = AVSampleBufferAudioRenderer()
            timeline.addRenderer(renderer)
            timeline.setRate(0, time: .zero)
            timeline.delaysRateChangeUntilHasSufficientMediaData = false
            defer {
                renderer.stopRequestingMediaData()
                timeline.rate = 0
                renderer.flush()
            }
            for quarter in 0..<5 {
                renderer.enqueue(try silence(at: CMTime(value: Int64(quarter), timescale: 4)))
            }
            try #require(!renderer.isReadyForMoreMediaData)
            let requested = DispatchSemaphore(value: 0)
            renderer.requestMediaDataWhenReady(on: DispatchQueue(label: "test.refill")) { requested.signal() }
            // Jump past every queued sample. The render callback must retire the stale audio and ask for more.
            timeline.setRate(1, time: CMTime(value: 3, timescale: 1))
            try #require(requested.wait(timeout: .now() + 5) == .success)
            timeline.setRate(0, time: .zero)
            #expect(renderer.isReadyForMoreMediaData)
            #expect(!renderer.hasSufficientMediaDataForReliablePlaybackStart)
        }

        @Test func queuedAudioIsTrimmedAndDeferredPlaybackCrossesAnExplicitBoundary() async throws {
            let renderer = AVSampleBufferAudioRenderer()
            let timeline = AVSampleBufferRenderSynchronizer()
            timeline.addRenderer(renderer)
            timeline.addRenderer(renderer)
            #expect(timeline.renderers.count == 1)
            timeline.setRate(0, time: .zero)
            let crossed = DispatchSemaphore(value: 0)
            let boundary = NSValue(time: CMTime(value: 1, timescale: 1))
            let token = timeline.addBoundaryTimeObserver(forTimes: [boundary], queue: .global()) { crossed.signal() }
            defer {
                timeline.removeTimeObserver(token)
                timeline.rate = 0
                renderer.flush()
            }
            renderer.enqueue(try silence(at: CMTime(value: 1, timescale: 2)))
            renderer.enqueue(try silence(at: .zero))
            #expect(renderer.hasSufficientMediaDataForReliablePlaybackStart)
            #expect(await renderer.flush(fromSourceTime: CMTime(value: 1, timescale: 20)))
            #expect(!renderer.hasSufficientMediaDataForReliablePlaybackStart)
            timeline.setRate(1, time: CMTime(value: 2, timescale: 1))
            renderer.enqueue(try silence(at: .zero))
            #expect(crossed.wait(timeout: .now() + 5) == .success)
            #expect(timeline.rate == 1)
            #expect(await timeline.removeRenderer(renderer, at: .invalid))
        }

        @Test func replacementRampKeepsOnlyTheNewEnvelopeAtItsStartTime() {
            let parameters = AVMutableAudioMixInputParameters()
            let range = CMTimeRange(start: .zero, duration: CMTime(value: 2, timescale: 1))
            parameters.setVolume(0.8, at: .zero)
            parameters.setVolumeRamp(fromStartVolume: 0, toEndVolume: 1, timeRange: range)
            var first: Float = -1, last: Float = -1, found = CMTimeRange.invalid
            #expect(parameters.getVolumeRamp(for: CMTime(value: 1, timescale: 1), startVolume: &first,
                                             endVolume: &last, timeRange: &found))
            #expect(first == 0 && last == 1 && found == range)
        }

        @Test func explicitContainerAndLayoutSurviveNumericSettings() throws {
            var layout = AudioChannelLayout()
            layout.mChannelLayoutTag = kAudioChannelLayoutTag_Stereo
            let data = withUnsafeBytes(of: &layout) { Data($0) }
            let settings: [String: Any] = [
                AVAudioFileTypeKey: 0x4149_4646, AVSampleRateKey: 44100, AVNumberOfChannelsKey: 2,
                AVLinearPCMBitDepthKey: 32, AVLinearPCMIsFloatKey: 2, AVChannelLayoutKey: data
            ]
            let format = try #require(AVAudioFormat(settings: settings))
            #expect(format.commonFormat == .pcmFormatFloat32)
            #expect(format.channelLayout?.layoutTag == kAudioChannelLayoutTag_Stereo)
            let url = URL(fileURLWithPath: "/tmp/recording.wav")
            #expect(_PCMContainer.kind(for: url, settings: settings) == .aiff)
        }
    }
}
