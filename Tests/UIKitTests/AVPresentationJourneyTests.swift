import AVFoundation
@testable import AVKit
import Foundation
import Testing
import UIKit
import UniformTypeIdentifiers

extension SharedStateTests {
@MainActor @Suite(.serialized) struct AVPresentationJourneyTests {
    private let second = CMTime(value: 1, timescale: 1)

    @Test func verticalCaptionRegionsKeepTheirGeometryAndWritingModeAfterArchiving() throws {
        let left = AVCaptionRegion.appleITTLeft, right = AVCaptionRegion.appleITTRight
        #expect(left.size == right.size && left.origin != right.origin)
        #expect(left.origin.x.value == 0 && right.origin.x.value == 85 && right.size.width.value == 15)
        #expect(left.writingMode == .topToBottomAndRightToLeft)
        let top = AVCaptionRegion.appleITTTop
        #expect(top.size == AVCaptionRegion.appleITTBottom.size && top.origin.y.value == 0)
        let region = AVMutableCaptionRegion(identifier: "speaker")
        region.origin = right.origin
        region.size = right.size
        region.displayAlignment = .center
        region.writingMode = right.writingMode
        region.scroll = .rollUp
        let data = try NSKeyedArchiver.archivedData(withRootObject: region, requiringSecureCoding: true)
        let decoded = try NSKeyedUnarchiver.unarchiveTopLevelObjectWithData(data)
        let restored = try #require(decoded as? AVMutableCaptionRegion)
        #expect(AVCaptionRegion.supportsSecureCoding && restored == region)
        #expect(restored.identifier == "speaker" && restored.scroll == .rollUp && restored.displayAlignment == .center)
        let snapshot = try #require(restored.copy() as? AVCaptionRegion)
        #expect(Set([snapshot, region]).count == 1)
        restored.origin = left.origin
        #expect(restored != snapshot && snapshot.origin == right.origin && snapshot.scroll == .rollUp)
    }

    @Test func localizedCaptionRetainsFormattingWhenAnEditorClearsTheOriginal() throws {
        let range = CMTimeRange(start: .zero, duration: second)
        let cue = AVMutableCaption("12 minutes", timeRange: range)
        cue.animation = .characterReveal
        cue.textAlignment = .center
        cue.region = .appleITTTop
        let digits = NSRange(location: 0, length: 2)
        let ruby = AVCaption.Ruby(text: "twelve", position: .after, alignment: .start)
        let plain = AVCaption.Ruby(text: "twelve")
        #expect(ruby.position == .after && ruby.alignment == .start && ruby.text == plain.text)
        #expect(ruby != plain && plain.position == .before)
        let annotation = try #require(ruby.copy() as? AVCaption.Ruby)
        #expect(Set([ruby, annotation, plain]).count == 2)
        cue.setTextColor(UIColor.white.cgColor, in: digits)
        cue.setBackgroundColor(UIColor.black.cgColor, in: digits)
        cue.setFontWeight(.bold, in: digits)
        cue.setFontStyle(.italic, in: digits)
        cue.setDecoration([.underline, .overline], in: digits)
        cue.setTextCombine(.twoDigits, in: digits)
        cue.setRuby(ruby, in: digits)
        let frozen = try #require(cue.copy() as? AVCaption)
        let copy = try #require(frozen.mutableCopy() as? AVMutableCaption)
        #expect(frozen == copy && frozen.hash == copy.hash)
        cue.removeTextColor(in: digits)
        cue.removeBackgroundColor(in: digits)
        cue.removeFontWeight(in: digits)
        cue.removeFontStyle(in: digits)
        cue.removeDecoration(in: digits)
        cue.removeTextCombine(in: digits)
        cue.removeRuby(in: digits)
        let first = cue.text.startIndex
        #expect(cue.textColor(at: first).0 == nil && cue.backgroundColor(at: first).0 == nil)
        #expect(cue.fontWeight(at: first).0 == .unknown && cue.fontStyle(at: first).0 == .unknown)
        #expect(cue.decoration(at: first).0.isEmpty && cue.textCombine(at: first).0 == .none && cue.ruby(at: first).0 == nil)
        #expect(frozen.fontStyle(at: first).0 == .italic && frozen.fontWeight(at: first).0 == .bold)
        #expect(frozen.textColor(at: first).0 != nil && frozen.backgroundColor(at: first).0 != nil)
        #expect(frozen.decoration(at: first).0 == [.underline, .overline])
        #expect(frozen.ruby(at: first).0 == ruby && frozen.textCombine(at: first).0 == .twoDigits)
        #expect(frozen.ruby(at: frozen.text.index(first, offsetBy: 2)).0 == nil)
        copy.text = "12 min"
        copy.timeRange = CMTimeRange(start: second, duration: second)
        #expect(copy != frozen && frozen.timeRange == range && frozen.text == "12 minutes")
        #expect(copy.animation == .characterReveal && copy.textAlignment == .center)
    }

    @Test func videoCropAndTransformRampsSurviveEditingAndArchiving() throws {
        let span = CMTimeRange(start: .zero, duration: second)
        let final = CGAffineTransform(translationX: 40, y: 25)
        let frame = CGRect(x: 0, y: 0, width: 640, height: 360)
        let crop = frame.insetBy(dx: 40, dy: 25)
        var config = AVVideoCompositionLayerInstruction.Configuration(trackID: 7)
        config.addTransformRamp(.init(timeRange: span, start: .identity, end: final))
        config.addCropRectangleRamp(.init(timeRange: span, start: frame, end: crop))
        config.addOpacityRamp(.init(timeRange: span, start: 0.25, end: 1))
        let layer = AVVideoCompositionLayerInstruction(configuration: config)
        let draft = try #require(layer.mutableCopy() as? AVMutableVideoCompositionLayerInstruction)
        draft.setTransform(final, at: second)
        draft.setCropRectangle(crop, at: second)
        let next = CMTimeRange(start: second, duration: second)
        draft.setTransformRamp(fromStart: final, toEnd: .identity, timeRange: next)
        draft.setCropRectangleRamp(fromStartCropRectangle: crop, toEndCropRectangle: frame, timeRange: next)
        let later = CMTime(value: 3, timescale: 2)
        #expect(draft.transformRamp(at: later)?.end == .identity && draft.cropRectangleRamp(at: later)?.end == frame)
        #expect(layer.transformRamp(at: .zero)?.end == final && layer.cropRectangleRamp(at: .zero)?.start == frame)
        let snapshot = try #require(layer.copy() as? AVVideoCompositionLayerInstruction)
        let instruction = AVVideoCompositionInstruction(configuration: .init(
            backgroundColor: UIColor.black.cgColor, enablePostProcessing: false, layerInstructions: [snapshot],
            requiredSourceSampleDataTrackIDs: [8], timeRange: span))
        let editable = try #require(instruction.mutableCopy() as? AVMutableVideoCompositionInstruction)
        editable.enablePostProcessing = true
        #expect(editable.enablePostProcessing && !instruction.enablePostProcessing)
        let saved = try #require(instruction.copy() as? AVVideoCompositionInstruction)
        let data = try NSKeyedArchiver.archivedData(withRootObject: saved, requiringSecureCoding: true)
        let decoded = try NSKeyedUnarchiver.unarchiveTopLevelObjectWithData(data)
        let restored = try #require(decoded as? AVVideoCompositionInstruction)
        #expect(restored.containsTweening && restored.timeRange == span && !restored.enablePostProcessing)
        #expect(restored.backgroundColor != nil && restored.requiredSourceSampleDataTrackIDs.map(\.int32Value) == [8])
        let result = try #require(restored.layerInstructions.first)
        #expect(result.trackID == 7 && result.transformRamp(at: .zero)?.end == final)
        #expect(result.cropRectangleRamp(at: .zero)?.end == crop && result.opacityRamp(at: .zero)?.start == 0.25)
    }

    @Test func playbackMetadataAndTimelineCanBeUsedAsCacheKeys() throws {
        let range = CMTimeRange(start: .zero, duration: second)
        let segment = AVPlaybackUserInterfaceTimelineSegment(timeRange: range, segmentType: .intro, marked: true,
                                                             requiresLinearPlayback: false, identifier: "opening")
        let copy = try #require(segment.copy() as? AVPlaybackUserInterfaceTimelineSegment)
        #expect(Set([segment, copy]).count == 1)
        let interstitial = AVInterstitialTimeRange(timeRange: range)
        let other = AVInterstitialTimeRange(timeRange: range)
        #expect(Set([interstitial, other]).count == 1 && interstitial.copy() as? AVInterstitialTimeRange == other)
        let position = AVPlaybackUserInterfacePlaybackPosition(position: second, hostTime: .zero, rate: 1)
        let paused = AVPlaybackUserInterfacePlaybackPosition(position: second, hostTime: .zero, rate: 0)
        let resumed = try #require(position.copy() as? AVPlaybackUserInterfacePlaybackPosition)
        #expect(Set([position, paused, resumed]).count == 2 && !position.isEqual(paused))
        let artwork = AVPlaybackUserInterfaceContentArtwork.artwork(url: URL(fileURLWithPath: "/poster.jpg"),
                                                                    contentType: .jpeg, size: CGSize(width: 80, height: 120))
        let poster = try #require(artwork.copy() as? AVPlaybackUserInterfaceContentArtwork)
        let info = AVPlaybackUserInterfaceContentMetadata(videoProperties: .init(presentationSize: artwork.size),
                                                         title: "Opening", artworkRepresentations: [artwork])
        let duplicate = AVPlaybackUserInterfaceContentMetadata(videoProperties: .init(presentationSize: poster.size),
                                                              title: "Opening", artworkRepresentations: [poster])
        #expect(Set([info, duplicate]).count == 1)
        let audio = AVPlaybackUserInterfaceMediaSelectionOption(displayName: "French", identifier: "fr",
                                                               language: Locale.Language(identifier: "fr"), mediaCharacteristics: [.audible])
        let option = try #require(audio.copy() as? AVPlaybackUserInterfaceMediaSelectionOption)
        #expect(option.language == Locale.Language(identifier: "fr") && option.identifier == "fr")
        let seek: AVPlaybackUserInterfaceSeekCapabilities = [.scanBackward, .scanForward]
        #expect(seek.contains(.scanForward) && !seek.contains(.seek))
    }

    @Test func playerWithoutMediaRetainsMenuChoicesAndReportsUnavailablePlayback() {
        let controller = AVPlayerViewController()
        let normal = AVPlaybackSpeed(rate: 1, localizedName: "Normal")
        let fast = AVPlaybackSpeed(rate: 2, localizedName: "Fast")
        controller.speeds = [normal, fast]
        controller.videoFrameAnalysisTypes = [.visualSearch, .machineReadableCode]
        #expect(controller.videoBounds == .zero)
        controller.loadViewIfNeeded()
        #expect(!controller.isReadyForDisplay && !controller.videoFrameAnalysisTypes.contains(.text))
        #expect(Set(controller.speeds).count == 2 && fast.localizedName == "Fast")
        let failure = AVKitError(AVKitError.pictureInPictureStartFailed, userInfo: [NSLocalizedDescriptionKey: "Unavailable"])
        let repeated = AVKitError(.pictureInPictureStartFailed)
        #expect(failure.userInfo[NSLocalizedDescriptionKey] as? String == "Unavailable")
        #expect(failure == repeated && Set([failure, repeated, AVKitError(AVKitError.unknown)]).count == 2)
        #expect((failure as NSError).code == -1001 && (failure as NSError).domain == AVKitErrorDomain)
    }
}
}
