@testable import AVFoundation
import CoreGraphics
import CoreMedia
import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import Testing

@Suite struct MediaFallbackPathTests {
    @Test func accessAndErrorLogsKeepColumnsWhenPlaybackNeverStarted() throws {
        let pending = AVPlayerItemAccessLogEvent()
        let access = AVPlayerItemAccessLog(_events: [pending])
        let snapshot = try #require(access.copy() as? AVPlayerItemAccessLog)
        pending._uri = "file:///changed.mov"
        let text = String(decoding: try #require(snapshot.extendedLogData()), as: UTF8.self)
        let line = try #require(text.split(separator: "\n").last)
        let columns = line.split(separator: " ").map(String.init)
        try #require(columns.count == 12)
        #expect(Array(columns.prefix(4)) == ["-", "-", "-", "-"])
        #expect(Array(columns.suffix(2)) == ["-", "-"])
        #expect(snapshot.events.first?.uri == nil && access.events.first?.uri != nil)

        let failure = AVPlayerItemErrorLogEvent(date: Date(timeIntervalSince1970: 0), uri: nil, statusCode: -50,
                                                  domain: "Input", comment: nil, sessionID: nil)
        let log = AVPlayerItemErrorLog(_events: [failure])
        let errors = String(decoding: try #require(log.extendedLogData()), as: UTF8.self)
        #expect(errors.hasSuffix(" - - -50 Input - -\n"))
        #expect(log.events.first?.errorStatusCode == -50)
    }

    @Test func propertyFailuresCompareByDomainAndCodeEvenWhenMessagesDiffer() {
        typealias Status = AVAsyncProperty<AVAsset, Int>.Status
        let first = Status.failed(NSError(domain: "Probe", code: 8))
        let retry = Status.failed(NSError(domain: "Probe", code: 8, userInfo: [NSLocalizedDescriptionKey: "No data"]))
        #expect(first == retry)
        #expect(first != Status.failed(NSError(domain: "Probe", code: 9)))
        #expect(first != Status.failed(NSError(domain: "Playback", code: 8)))
        let subtypes = [NSNumber(value: 1.5), NSNumber(value: 3)]
        let error = AVError(.invalidSourceMedia, userInfo: [AVErrorMediaSubTypeKey: subtypes])
        #expect(error.mediaSubtypes == [1, 3])
        #expect(error.persistentTrackID == nil)
    }

    @Test func incompleteMetadataStaysSearchableWithoutInventingAnIdentifier() {
        let note = AVMutableMetadataItem()
        #expect(note.identifier == nil && note.value == nil)
        note.key = "score" as NSString
        note.value = NSNumber(value: Float(2.5))
        #expect(note.dataType == "com.apple.metadata.datatype.float64")
        let selected = AVMetadataItem.metadataItems(from: [note], withKey: "score" as NSString, keySpace: nil)
        #expect(selected.first === note)
        #expect(AVMetadataItem.metadataItems(from: [note], filteredBy: .forSharing()).first === note)
        let count = AVMutableMetadataItem()
        count.value = NSNumber(value: 4)
        count.extendedLanguageTag = "fr-CA"
        #expect(count.dataType == "com.apple.metadata.datatype.int64")
        let sorted = AVMetadataItem.metadataItems(from: [note, count], filteredAndSortedAccordingToPreferredLanguages: ["", "fr"])
        #expect(sorted.first === count && sorted.last === note)
    }

    @Test func olderInstructionArchivesRecoverUsableTimingWithoutLayerData() throws {
        let range = CMTimeRange(start: .zero, duration: CMTime(value: 3, timescale: 1))
        let writer = NSKeyedArchiver(requiringSecureCoding: false)
        writer.encode(range, forKey: "timeRange")
        writer.encode(23, forKey: "trackID")
        for key in ["layerInstructions", "requiredSourceSampleDataTrackIDs", "backgroundColor", "transforms", "crops", "opacities"] {
            writer.encode("unknown", forKey: key)
        }
        writer.finishEncoding()
        let reader = try NSKeyedUnarchiver(forReadingFrom: writer.encodedData)
        defer { reader.finishDecoding() }
        let instruction = try #require(AVVideoCompositionInstruction(coder: reader))
        #expect(instruction.timeRange == range)
        #expect(instruction.layerInstructions.isEmpty && instruction.requiredSourceSampleDataTrackIDs.isEmpty)
        #expect(instruction.enablePostProcessing && !instruction.containsTweening)
        #expect(instruction.backgroundColor == nil)
        let layer = try #require(AVVideoCompositionLayerInstruction(coder: reader))
        #expect(layer.trackID == 23)
        #expect(layer.transformRamp(at: .zero) == nil)
        #expect(layer.opacityRamp(at: .zero) == nil)
        #expect(layer.cropRectangleRamp(at: .zero) == nil)
    }

    @Test func cropAloneBlocksPassthroughAndSurvivesAnInstructionCopy() throws {
        let layer = AVMutableVideoCompositionLayerInstruction()
        layer.trackID = 42
        let instruction = AVMutableVideoCompositionInstruction()
        instruction.layerInstructions = [layer]
        #expect(instruction.passthroughTrackID == 42)
        layer.setCropRectangle(CGRect(x: 15, y: 10, width: 128, height: 90), at: .zero)
        instruction.layerInstructions = [layer]
        let copy = try #require(instruction.copy() as? AVVideoCompositionInstruction)
        #expect(copy.containsTweening && copy.passthroughTrackID == 0)
        #expect(copy.layerInstructions.first?.cropRectangleRamp(at: .zero)?.start.width == 128)
    }

    @Test func identicalCaptionColorsJoinAcrossDifferentColorObjects() throws {
        let range = CMTimeRange(start: .zero, duration: CMTime(value: 2, timescale: 1))
        let text = "ABCD"
        let caption = AVMutableCaption(text, timeRange: range)
        for offset in [0, 2] {
            let blue = CGColor(red: 0, green: 0.25, blue: 1, alpha: 1)
            caption.setTextColor(blue, in: NSRange(location: offset, length: 2))
        }
        let (_, full) = caption.textColor(at: text.index(after: text.startIndex))
        #expect(String(text[full]) == text)
        caption.setTextColor(CGColor(red: 1, green: 0, blue: 0, alpha: 1), in: NSRange(location: 2, length: 2))
        let (_, prefix) = caption.textColor(at: text.startIndex)
        #expect(String(text[prefix]) == "AB")
    }

    @Test func ditheredStereoConversionStaysWithinTwoIntegerStepsOfTheInput() throws {
        let source = try #require(AVAudioFormat(standardFormatWithSampleRate: 44100, channels: 2))
        let target = try #require(AVAudioFormat(commonFormat: .pcmFormatInt16, sampleRate: 44100, channels: 2, interleaved: false))
        let input = try #require(AVAudioPCMBuffer(pcmFormat: source, frameCapacity: 32))
        let output = try #require(AVAudioPCMBuffer(pcmFormat: target, frameCapacity: 32))
        input.frameLength = 32
        let floats = try #require(input.floatChannelData)
        for frame in 0..<32 {
            floats[0][frame] = 0.5
            floats[1][frame] = -0.5
        }
        let converter = try #require(AVAudioConverter(from: source, to: target))
        converter.dither = true
        try converter.convert(to: output, from: input)
        try #require(output.frameLength == 32)
        let samples = try #require(output.int16ChannelData)
        for frame in 0..<32 {
            #expect(abs(Int(samples[0][frame]) - 16384) <= 2)
            #expect(abs(Int(samples[1][frame]) + 16384) <= 2)
        }
    }

    @Test func encodedFormatsCanDefaultTheirRateAndCarryAnExplicitChannelLayout() throws {
        let settings: [String: Any] = [AVFormatIDKey: kAudioFormatMPEG4AAC, AVNumberOfChannelsKey: 2]
        let encoded = try #require(AVAudioFormat(settings: settings))
        #expect(encoded.sampleRate == 44100 && encoded.channelCount == 2)
        #expect(AVAudioFormat(settings: [AVFormatIDKey: kAudioFormatLinearPCM, AVNumberOfChannelsKey: 1]) == nil)
        var stream = encoded.streamDescription.pointee
        stream.mChannelsPerFrame = 0
        #expect(AVAudioFormat(streamDescription: &stream) == nil)
        let stereo = try #require(AVAudioChannelLayout(layoutTag: kAudioChannelLayoutTag_Stereo))
        let withLayout = try #require(AVAudioFormat(streamDescription: &stream, channelLayout: stereo))
        #expect(withLayout.channelLayout?.channelCount == 2)
        stream.mChannelsPerFrame = 1
        #expect(AVAudioFormat(streamDescription: &stream, channelLayout: stereo) == nil)
    }

    @Test func outputRecommendationsKeepContainerByteOrderWithoutARecordingSession() throws {
        let output = AVCaptureAudioDataOutput()
        for type: AVFileType in [.aiff, .aifc, .wav, .caf] {
            let settings = try #require(output.recommendedAudioSettingsForAssetWriter(writingTo: type))
            #expect(settings[AVLinearPCMIsBigEndianKey] as? Bool == (type == .aiff || type == .aifc))
            #expect(settings[AVLinearPCMBitDepthKey] as? Int == 16)
        }
        let empty = AVAudioSessionRouteDescription(inputs: [], outputs: [])
        let input = AVAudioSessionPortDescription(portType: .usbAudio, portName: "Desk", uid: "1")
        let inputOnly = AVAudioSessionRouteDescription(inputs: [input], outputs: [])
        #expect(Set([empty, inputOnly]).count == 2)
    }

    @available(*, deprecated)
    @Test func pendingDownloadUsesAnEscapedPackageNameAndSkipsAudioOnlyVariants() throws {
        let source = """
        #EXTM3U
        #EXT-X-STREAM-INF:BANDWIDTH=100
        audio.m3u8
        #EXT-X-STREAM-INF:BANDWIDTH=500,RESOLUTION=640x360
        video.m3u8
        """
        let url = URL(fileURLWithPath: "/playlist/master.m3u8")
        let playlist = try #require(_HLSPlaylist(data: Data(source.utf8), baseURL: url))
        let session = AVAssetDownloadURLSession(configuration: .ephemeral, assetDownloadDelegate: nil, delegateQueue: nil)
        defer {
            session._transfers.invalidateAndCancel()
            session.invalidateAndCancel()
        }
        let size = NSValue(size: CGSize(width: 0, height: 250))
        let asset = AVURLAsset(url: url)
        let task = try #require(session.makeAssetDownloadTask(asset: asset, assetTitle: "Item/01", assetArtworkData: nil,
                            options: [AVAssetDownloadTaskMinimumRequiredPresentationSizeKey: size]))
        #expect(task.state == .suspended)
        let destination = task.destinationURL
        #expect(destination.lastPathComponent.hasPrefix("Item_01_"))
        #expect(destination.pathExtension == "movpkg")
        #expect(task._chooseVariant(playlist)?.uri.lastPathComponent == "video.m3u8")
        #expect(_AssetDownloadPackage.newLocation(title: nil).lastPathComponent.hasPrefix("Asset_"))
        #expect(_AssetDownloadPackage.mediaExtension(_HLSPlaylist()) == "ts")
    }

    @available(*, deprecated)
    @Test func unloadedAssetSuppliesEmptyVideoDefaultsWithoutStartingALoad() throws {
        let url = try #require(URL(string: "preview://draft/scene"))
        let draft = AVURLAsset(url: url)
        let prototype = AVMutableVideoCompositionInstruction()
        let values: [AVVideoComposition] = [
            AVVideoComposition(propertiesOf: draft),
            AVMutableVideoComposition(propertiesOf: draft),
            AVMutableVideoComposition(propertiesOf: draft, prototypeInstruction: prototype),
        ]
        let range = CMTimeRange(start: .zero, duration: CMTime(value: 1, timescale: 1))
        for value in values {
            #expect(value.frameDuration == CMTime(value: 1, timescale: 30))
            #expect(value.renderSize == .zero && value.instructions.isEmpty)
            #expect(!value.isValid(for: nil, timeRange: range, validationDelegate: nil))
        }
        #expect(draft.unusedTrackID() == 1)
        #expect(draft._infoNow() == nil)
    }

    @Test func clearingAllSegmentsKeepsTheEditableTrackForReuse() throws {
        let composition = AVMutableComposition(urlAssetInitializationOptions: nil)
        #expect(composition.unusedTrackID() == 1)
        let track = try #require(composition.addMutableTrack(withMediaType: .video, preferredTrackID: 6))
        let range = CMTimeRange(start: .zero, duration: CMTime(value: 3, timescale: 1))
        track.segments = [AVCompositionTrackSegment(timeRange: range)]
        let before: [AVCompositionTrackSegment] = track.segments
        #expect(before.count == 1 && composition.duration == range.duration)
        track.segments = nil
        let after: [AVCompositionTrackSegment] = track.segments
        #expect(after.isEmpty && composition.duration == .zero)
        #expect(composition.unusedTrackID() == 7)
        track.segments = before
        #expect(composition.duration == range.duration)
    }
}
