@testable import AVFoundation
import CoreMedia
import Foundation
import Testing

/// Small generated media for the reader and writer: a tone as 16-bit PCM, and made-up "video" frames.
private enum Media {
    static func pcmFormat(rate: Double = 44100, channels: UInt32 = 2) throws -> CMFormatDescription {
        var asbd = AudioStreamBasicDescription()
        asbd.mSampleRate = rate
        asbd.mFormatID = kAudioFormatLinearPCM
        asbd.mFormatFlags = kAudioFormatFlagIsSignedInteger | kAudioFormatFlagIsPacked
        asbd.mBitsPerChannel = 16
        asbd.mChannelsPerFrame = channels
        asbd.mFramesPerPacket = 1
        asbd.mBytesPerFrame = 2 * channels
        asbd.mBytesPerPacket = 2 * channels
        return try CMFormatDescription(audioStreamBasicDescription: asbd, layoutSize: 0, layout: nil, magicCookie: nil)
    }

    /// `frames` frames of a ramp starting at `first`, in every channel.
    static func pcm(frames: Int, first: Int, at time: CMTime, format: CMFormatDescription) throws -> CMSampleBuffer {
        let channels = Int(format.audioStreamBasicDescription!.mChannelsPerFrame)
        var data = Data()
        for i in 0..<frames {
            let value = Int16(truncatingIfNeeded: (first + i) * 7)
            for _ in 0..<channels { withUnsafeBytes(of: value.littleEndian) { data += $0 } }
        }
        return try CMSampleBuffer(dataBuffer: _blockBuffer(data), formatDescription: format, numSamples: frames, presentationTimeStamp: time,
                                  packetDescriptions: [])
    }

    static func frame(_ index: Int, format: CMFormatDescription, sync: Bool) throws -> CMSampleBuffer {
        let bytes = Data((0..<(20 + index)).map { UInt8(truncatingIfNeeded: $0 &+ index) })
        let timing = CMSampleTimingInfo(duration: CMTime(value: 1, timescale: 10), presentationTimeStamp: CMTime(value: Int64(index), timescale: 10),
                                        decodeTimeStamp: .invalid)
        let buffer = try CMSampleBuffer(dataBuffer: _blockBuffer(bytes), formatDescription: format, numSamples: 1, sampleTimings: [timing],
                                        sampleSizes: [bytes.count])
        if !sync { buffer.sampleAttachments[0][.notSync] = true }
        return buffer
    }

    static func url(_ ext: String) -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("ReaderWriter-\(UUID().uuidString).\(ext)")
    }

    /// Writes three 0.1 s buffers of the ramp.
    static func writeTone(to url: URL, fileType: AVFileType, settings: [String: Any]?) async throws -> AVAssetWriter {
        let writer = try AVAssetWriter(outputURL: url, fileType: fileType)
        let format = try pcmFormat()
        let input = AVAssetWriterInput(mediaType: .audio, outputSettings: settings, sourceFormatHint: format)
        #expect(writer.canAdd(input))
        writer.add(input)
        #expect(writer.startWriting())
        writer.startSession(atSourceTime: .zero)
        for i in 0..<3 {
            #expect(input.isReadyForMoreMediaData)
            #expect(input.append(try pcm(frames: 4410, first: i * 4410, at: CMTime(value: Int64(i * 4410), timescale: 44100), format: format)))
        }
        input.markAsFinished()
        await writer.finishWriting()
        return writer
    }

    static func frames(of output: AVAssetReaderOutput) -> (buffers: Int, frames: Int, data: Data) {
        var buffers = 0, frames = 0
        var data = Data()
        while let buffer = output.copyNextSampleBuffer() {
            buffers += 1
            frames += buffer.numSamples
            data += (try? buffer.dataBuffer?.dataBytes()) ?? Data()
        }
        return (buffers, frames, data)
    }
}

extension SharedStateTests {
@MainActor @Suite(.serialized) struct AVAssetReaderWriterTests {
    @Test func waveFileRoundTripsThroughTheWriterAndReader() async throws {
        let url = Media.url("wav")
        defer { try? FileManager.default.removeItem(at: url) }
        let settings: [String: Any] = [AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: 44100, AVNumberOfChannelsKey: 2,
                                       AVLinearPCMBitDepthKey: 16, AVLinearPCMIsFloatKey: false, AVLinearPCMIsBigEndianKey: false]
        let writer = try await Media.writeTone(to: url, fileType: .wav, settings: settings)
        #expect(writer.status == .completed && writer.error == nil)
        let asset = AVURLAsset(url: url)
        let duration = try await asset.load(.duration)
        #expect(abs(duration.seconds - 0.3) < 0.001)
        let track = try #require(try await asset.loadTracks(withMediaType: .audio).first)
        let reader = try AVAssetReader(asset: asset)
        let output = AVAssetReaderTrackOutput(track: track, outputSettings: nil)
        #expect(reader.canAdd(output))
        reader.add(output)
        #expect(reader.startReading() && reader.status == .reading)
        let read = Media.frames(of: output)
        #expect(read.frames == 13230 && reader.status == .completed)
        // The first frames are the ramp's: 0, 7, 14 in both channels.
        let samples = read.data.withUnsafeBytes { Array($0.bindMemory(to: Int16.self).prefix(6)) }
        #expect(samples == [0, 0, 7, 7, 14, 14])
    }

    @Test func readerTimeRangeTrimsLinearPCMToTheFrame() async throws {
        let url = Media.url("mov")
        defer { try? FileManager.default.removeItem(at: url) }
        _ = try await Media.writeTone(to: url, fileType: .mov, settings: nil)
        let asset = AVURLAsset(url: url)
        let track = try #require(try await asset.loadTracks(withMediaType: .audio).first)
        let reader = try AVAssetReader(asset: asset)
        reader.timeRange = CMTimeRange(start: CMTime(value: 4410, timescale: 44100), duration: CMTime(value: 4410, timescale: 44100))
        let output = AVAssetReaderTrackOutput(track: track, outputSettings: [AVFormatIDKey: kAudioFormatLinearPCM, AVLinearPCMIsFloatKey: true,
                                                                             AVLinearPCMBitDepthKey: 32, AVNumberOfChannelsKey: 1])
        reader.add(output)
        #expect(reader.startReading())
        var first: CMTime?
        var frames = 0
        while let buffer = output.copyNextSampleBuffer() {
            if first == nil { first = buffer.presentationTimeStamp }
            frames += buffer.numSamples
            let asbd = try #require(buffer.formatDescription?.audioStreamBasicDescription)
            #expect(asbd.mChannelsPerFrame == 1 && asbd.mBitsPerChannel == 32)
        }
        #expect(frames == 4410 && first == CMTime(value: 4410, timescale: 44100))
    }

    @Test func passthroughFramesKeepTheirBytesSyncFlagsAndTiming() async throws {
        let url = Media.url("mp4")
        defer { try? FileManager.default.removeItem(at: url) }
        let format = try CMFormatDescription(videoCodecType: .jpeg, width: 64, height: 48)
        let writer = try AVAssetWriter(outputURL: url, fileType: .mp4)
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: nil, sourceFormatHint: format)
        writer.add(input)
        #expect(writer.startWriting())
        writer.startSession(atSourceTime: .zero)
        for i in 0..<10 { #expect(input.append(try Media.frame(i, format: format, sync: i % 5 == 0))) }
        input.markAsFinished()
        await writer.finishWriting()
        #expect(writer.status == .completed)

        let asset = AVURLAsset(url: url)
        let track = try #require(try await asset.loadTracks(withMediaType: .video).first)
        let reader = try AVAssetReader(asset: asset)
        let output = AVAssetReaderTrackOutput(track: track, outputSettings: nil)
        reader.add(output)
        #expect(reader.startReading())
        var index = 0
        while let buffer = output.copyNextSampleBuffer() {
            let expected = try Media.frame(index, format: format, sync: index % 5 == 0)
            #expect(try buffer.dataBuffer?.dataBytes() == expected.dataBuffer?.dataBytes())
            #expect(buffer.presentationTimeStamp == CMTime(value: Int64(index), timescale: 10))
            #expect((buffer.sampleAttachments[0][.notSync] as? Bool ?? false) == (index % 5 != 0))
            index += 1
        }
        #expect(index == 10)

        // Cursors walk the same samples.
        let cursor = try #require(track.makeSampleCursorAtFirstSampleInDecodeOrder())
        #expect(cursor.currentSampleSyncInfo.sampleIsFullSync.boolValue)
        #expect(cursor.stepInDecodeOrder(byCount: 3) == 3 && !cursor.currentSampleSyncInfo.sampleIsFullSync.boolValue)
        #expect(cursor.currentSampleStorageRange.length == 23)
        #expect(cursor.stepInDecodeOrder(byCount: 100) == 6)
        var pinned: ObjCBool = false
        let moved = cursor.step(byPresentationTime: CMTime(value: -5, timescale: 10), wasPinned: &pinned)
        #expect(moved == CMTime(value: -5, timescale: 10) && !pinned.boolValue)
        let last = try #require(track.makeSampleCursorAtLastSampleInDecodeOrder())
        #expect(cursor.comparePositionInDecodeOrder(withPositionOf: last) == .orderedAscending)
        let generator = AVSampleBufferGenerator(asset: asset, timebase: nil)
        let request = AVSampleBufferRequest(start: cursor)
        let made = try generator.makeSampleBuffer(for: request)
        #expect(try made.dataBuffer?.dataBytes() == Media.frame(4, format: format, sync: false).dataBuffer?.dataBytes())
        let at = try #require(track.makeSampleCursor(presentationTimeStamp: CMTime(value: 65, timescale: 100)))
        #expect(at.presentationTimeStamp == CMTime(value: 6, timescale: 10))
    }

    @Test func timedMetadataRoundTripsThroughAdaptors() async throws {
        let url = Media.url("mov")
        defer { try? FileManager.default.removeItem(at: url) }
        let title = AVMutableMetadataItem()
        title.identifier = .quickTimeMetadataTitle
        title.value = "Chapter one" as NSString
        title.dataType = kCMMetadataBaseDataType_UTF8 as String
        let group = AVTimedMetadataGroup(items: [title], timeRange: CMTimeRange(start: .zero, duration: CMTime(value: 1, timescale: 1)))
        let format = try #require(group.copyFormatDescription())
        let writer = try AVAssetWriter(outputURL: url, fileType: .mov)
        let input = AVAssetWriterInput(mediaType: .metadata, outputSettings: nil, sourceFormatHint: format)
        let adaptor = AVAssetWriterInputMetadataAdaptor(assetWriterInput: input)
        writer.add(input)
        #expect(writer.startWriting())
        writer.startSession(atSourceTime: .zero)
        #expect(adaptor.append(group))
        input.markAsFinished()
        await writer.finishWriting()
        #expect(writer.status == .completed)

        let asset = AVURLAsset(url: url)
        let track = try #require(try await asset.loadTracks(withMediaType: .metadata).first)
        let reader = try AVAssetReader(asset: asset)
        let output = AVAssetReaderTrackOutput(track: track, outputSettings: nil)
        let reading = AVAssetReaderOutputMetadataAdaptor(assetReaderTrackOutput: output)
        reader.add(output)
        #expect(reader.startReading())
        let back = try #require(reading.nextTimedMetadataGroup())
        #expect(back.items.first?.identifier == .quickTimeMetadataTitle)
        #expect(back.items.first?.stringValue == "Chapter one")
        #expect(back.timeRange.duration == CMTime(value: 1, timescale: 1))
    }

    @Test func writerRefusesAnExistingFileAndUnsupportedSettings() throws {
        let url = Media.url("wav")
        try Data([1]).write(to: url)
        defer { try? FileManager.default.removeItem(at: url) }
        let writer = try AVAssetWriter(outputURL: url, fileType: .wav)
        #expect(!writer.canApply(outputSettings: [AVFormatIDKey: kAudioFormatMPEG4AAC], forMediaType: .audio))
        #expect(!writer.canApply(outputSettings: nil, forMediaType: .video))
        writer.add(AVAssetWriterInput(mediaType: .audio, outputSettings: [AVFormatIDKey: kAudioFormatLinearPCM], sourceFormatHint: try Media.pcmFormat()))
        #expect(!writer.startWriting())
        #expect(writer.status == .failed && (writer.error as? AVError)?.code == .fileAlreadyExists)
    }

    @Test func compositionOfAWaveFileReadsThroughTheAudioMixOutput() async throws {
        let url = Media.url("wav")
        defer { try? FileManager.default.removeItem(at: url) }
        let settings: [String: Any] = [AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: 22050, AVNumberOfChannelsKey: 1, AVLinearPCMBitDepthKey: 16]
        _ = try await Media.writeTone(to: url, fileType: .wav, settings: settings)
        let source = AVURLAsset(url: url)
        let sourceTrack = try #require(try await source.loadTracks(withMediaType: .audio).first)
        #expect(sourceTrack.formatDescriptions.count == 1)
        let composition = AVMutableComposition()
        let track = try #require(composition.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid))
        let tenth = CMTime(value: 1, timescale: 10)
        try track.insertTimeRange(CMTimeRange(start: tenth, duration: tenth), of: sourceTrack, at: .zero)
        #expect(source.compatibleTrack(for: track) === sourceTrack)
        let reader = try AVAssetReader(asset: composition)
        let output = AVAssetReaderAudioMixOutput(audioTracks: [track], audioSettings: nil)
        reader.add(output)
        #expect(reader.startReading())
        let read = Media.frames(of: output)
        // A tenth of a second at the source's 22.05 kHz.
        #expect(read.frames == 2205)
    }

    @Test func outputSettingsAssistantFitsTheSource() throws {
        #expect(AVOutputSettingsAssistant.availableOutputSettingsPresets().contains(.preset1280x720))
        #expect(AVOutputSettingsAssistant(preset: .mvhevc960x960) == nil)
        let assistant = try #require(AVOutputSettingsAssistant(preset: .preset1280x720))
        assistant.sourceVideoFormat = try CMFormatDescription(videoCodecType: .h264, width: 1920, height: 800)
        assistant.sourceVideoAverageFrameDuration = CMTime(value: 1, timescale: 25)
        let video = try #require(assistant.videoSettings)
        #expect(video[AVVideoWidthKey] as? Int == 1280 && video[AVVideoHeightKey] as? Int == 534)
        let compression = try #require(video[AVVideoCompressionPropertiesKey] as? [String: Any])
        #expect(compression[AVVideoMaxKeyFrameIntervalKey] as? Int == 50)
        assistant.sourceAudioFormat = try Media.pcmFormat(rate: 48000, channels: 6)
        let audio = try #require(assistant.audioSettings)
        #expect(audio[AVNumberOfChannelsKey] as? Int == 2 && audio[AVSampleRateKey] as? Double == 48000)
        #expect(assistant.outputFileType == .mp4)
    }

    @Test func textStyleRulesAndInterstitialEventsKeepWhatTheyAreGiven() throws {
        let rule = try #require(AVTextStyleRule(textMarkupAttributes: ["Bold": true], textSelector: "speaker"))
        let list = AVTextStyleRule.propertyList(for: [rule])
        let back = try #require(AVTextStyleRule.textStyleRules(fromPropertyList: list))
        #expect(back.count == 1 && back[0].isEqual(rule) && back[0].textSelector == "speaker")
        #expect(AVTextStyleRule.textStyleRules(fromPropertyList: "nope") == nil)
        let item = AVPlayerItem(url: URL(fileURLWithPath: "/tmp/none.mp4"))
        let event = AVPlayerInterstitialEvent(primaryItem: item, identifier: "break", time: CMTime(value: 30, timescale: 1), templateItems: [],
                                              restrictions: [.constrainsSeekingForwardInPrimaryContent], resumptionOffset: .zero)
        event.cue = .joinCue
        let copy = try #require(event.copy() as? AVPlayerInterstitialEvent)
        #expect(copy.identifier == "break" && copy.primaryItem === item && copy.cue == .joinCue && copy.resumptionOffset == .zero)
        #expect(copy.restrictions.contains(.constrainsSeekingForwardInPrimaryContent) && copy.playoutLimit == .invalid)
    }
}
}
