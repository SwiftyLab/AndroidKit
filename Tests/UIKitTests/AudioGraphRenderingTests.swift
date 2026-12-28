@testable import AVFoundation
import Foundation
import Testing

extension SharedStateTests {
@MainActor @Suite(.serialized) struct AudioGraphRenderingTests {
    @Test func offlineInputDeinterleavesFramesAndHonorsMuteWithoutOpeningAMicrophone() throws {
        let input = AVAudioInputNode()
        let format = try #require(AVAudioFormat(standardFormatWithSampleRate: 48_000, channels: 2))
        #expect(input.outputFormat(forBus: 0).channelCount == 1)
        #expect(input.presentationLatency == 0 && input.outputPresentationLatency == 0)
        input._outputFormats[0] = format
        var samples: [Float] = [0.25, -0.25, 0.5, -0.5, 0.75, -0.75]
        samples.withUnsafeMutableBufferPointer {
            input._captured($0.baseAddress!, frames: 3, channels: 2, feedsGraph: true, sampleTime: 0)
        }
        let block = input._pull(bus: 0, frames: 2, cycle: 1, sampleTime: 0)
        let channels = try #require(block.floatChannelData)
        #expect(channels[0][0] == 0.25 && channels[1][1] == -0.5)
        #expect(input._pull(bus: 0, frames: 2, cycle: 1, sampleTime: 0) === block)
        let tail = input._pull(bus: 0, frames: 2, cycle: 2, sampleTime: 2)
        let remaining = try #require(tail.floatChannelData)
        #expect(remaining[0][0] == 0.75 && remaining[1][0] == -0.75)
        #expect(remaining[0][1] == 0 && remaining[1][1] == 0)
        input.isVoiceProcessingInputMuted = true
        samples.withUnsafeMutableBufferPointer {
            input._captured($0.baseAddress!, frames: 3, channels: 2, feedsGraph: true, sampleTime: 4)
        }
        input.isVoiceProcessingInputMuted = false
        let muted = input._pull(bus: 0, frames: 3, cycle: 3, sampleTime: 4)
        let values = try #require(muted.floatChannelData)
        #expect(values[0][0] == 0 && values[1][2] == 0)
    }

    @Test func detachedTapAggregatesInputBlocksWithTheFirstFrameTime() async throws {
        let input = AVAudioInputNode()
        let result: (Int64, Float, Float) = await withCheckedContinuation { continuation in
            input.installAudioTap(onBus: 0, bufferSize: 64, format: nil) { buffer, time in
                let channel = buffer.floatChannelData![0]
                continuation.resume(returning: (time.sampleTime, channel[0], channel[63]))
            }
            for n in 0..<2 {
                var data = [Float](repeating: n == 0 ? -0.75 : 0.25, count: 32)
                data.withUnsafeMutableBufferPointer {
                    input._captured($0.baseAddress!, frames: 32, channels: 1, feedsGraph: false, sampleTime: 120 + Int64(n * 32))
                }
            }
        }
        input.removeTap(onBus: 0)
        #expect(result.0 == 120 && result.1 == -0.75 && result.2 == 0.25)
    }

    @Test func disconnectedNodesRenderSilenceAndResetTheirCachedBuffers() throws {
        let engine = AVAudioEngine()
        #expect(!engine.isInManualRenderingMode && engine.manualRenderingMode == .offline)
        #expect(engine.manualRenderingFormat.channelCount == 2 && engine.manualRenderingMaximumFrameCount == 0)
        let output = AVAudioOutputNode()
        #expect(output.outputFormat(forBus: 0).sampleRate == 44_100)
        for node in [AVAudioNode(), AVAudioUnitEffect(), AVAudioUnitTimeEffect()] {
            #expect(node._rate == 44_100 && node.inputFormat(forBus: 0).sampleRate == 44_100)
            #expect(node.outputFormat(forBus: 0).channelCount == 2)
            let block = node._pull(bus: 0, frames: 8, cycle: 1, sampleTime: 0)
            let samples = try #require(block.floatChannelData)
            #expect(samples[0][0] == 0 && samples[1][7] == 0)
            node.reset()
            #expect(node._pull(bus: 0, frames: 8, cycle: 1, sampleTime: 0) !== block)
        }
    }

    @Test func shelfFiltersKeepIndependentChannelHistory() {
        let impulse: [Float] = [1] + Array(repeating: 0, count: 31)
        var identity = _Biquad()
        var unaffected = impulse
        identity.run(&unaffected, frames: 32, channel: 0)
        #expect(unaffected == impulse)
        for type in [AVAudioUnitEQFilterType.lowShelf, .highShelf, .resonantLowShelf, .resonantHighShelf] {
            var filter = _Biquad.coefficients(type, frequency: 2_000, bandwidth: 1, gain: 6, rate: 48_000)
            var left = impulse
            var right = [Float](repeating: 0, count: 32)
            filter.run(&left, frames: 32, channel: 0)
            filter.run(&right, frames: 32, channel: 1)
            #expect(left != impulse && left.allSatisfy(\.isFinite))
            #expect(right.allSatisfy { $0 == 0 })
        }
    }
}
}
