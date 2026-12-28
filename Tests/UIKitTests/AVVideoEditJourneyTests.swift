import AVFoundation
import CoreGraphics
import CoreMedia
import Foundation
import Testing

private final class VideoEditValidator: NSObject, AVVideoCompositionValidationHandling {}

private final class PassthroughInstruction: NSObject, AVVideoCompositionInstructionProtocol, @unchecked Sendable {
    let timeRange = CMTimeRange(start: .zero, duration: CMTime(value: 2, timescale: 1))
    let enablePostProcessing = false
    let containsTweening = false
    let requiredSourceTrackIDs: [NSValue]? = nil
    let passthroughTrackID: CMPersistentTrackID = 1
}

extension SharedStateTests {
@MainActor @Suite(.serialized) struct AVVideoEditJourneyTests {
    private let range = CMTimeRange(start: .zero, duration: CMTime(value: 2, timescale: 1))

    private func load<T: Sendable>(_ start: (@escaping @Sendable (T?, (any Error)?) -> Void) -> Void) async throws -> T {
        try await withCheckedThrowingContinuation { continuation in
            start { value, error in
                if let value { continuation.resume(returning: value) }
                else { continuation.resume(throwing: error ?? AVError(.unknown)) }
            }
        }
    }

    private func validateSynchronously(_ composition: AVVideoComposition, asset: AVAsset) -> Bool {
        composition.isValid(for: asset, timeRange: range, validationDelegate: nil)
    }

    @Test func compositionFactoriesAgreeOnTheImportedMovieAndHonorPrototypeSettings() async throws {
        let url = try MP4Builder.write(MP4Builder.movie())
        defer { try? FileManager.default.removeItem(at: url) }
        let asset = AVURLAsset(url: url)
        let prototype = AVMutableVideoCompositionInstruction()
        prototype.enablePostProcessing = false
        prototype.backgroundColor = CGColor(gray: 0.5, alpha: 1)
        let filter: @Sendable (AVAsynchronousCIImageFilteringRequest) -> Void = { _ in
            Issue.record("Creating a composition should not start rendering frames")
        }
        let fixed: AVVideoComposition = try await load { AVVideoComposition.videoComposition(withPropertiesOf: asset, completionHandler: $0) }
        let mutable: AVMutableVideoComposition = try await load {
            AVMutableVideoComposition.videoComposition(withPropertiesOf: asset, completionHandler: $0)
        }
        let templated: AVMutableVideoComposition = try await load {
            AVMutableVideoComposition.videoComposition(withPropertiesOf: asset, prototypeInstruction: prototype, completionHandler: $0)
        }
        let filtered: AVVideoComposition = try await load {
            AVVideoComposition.videoComposition(with: asset, applyingCIFiltersWithHandler: filter, completionHandler: $0)
        }
        let mutableFiltered: AVMutableVideoComposition = try await load {
            AVMutableVideoComposition.videoComposition(with: asset, applyingCIFiltersWithHandler: filter, completionHandler: $0)
        }
        let prototypes = [templated, AVMutableVideoComposition(propertiesOf: asset, prototypeInstruction: prototype),
                          AVMutableVideoComposition(propertiesOfAsset: asset, prototypeInstruction: prototype)]
        for value in prototypes {
            let instruction = try #require(value.instructions.first as? AVVideoCompositionInstruction)
            #expect(!instruction.enablePostProcessing && instruction.backgroundColor === prototype.backgroundColor)
        }
        let compositions: [AVVideoComposition] = [
            fixed, mutable, filtered, mutableFiltered, templated, AVVideoComposition(propertiesOf: asset),
            AVVideoComposition(propertiesOfAsset: asset), AVMutableVideoComposition(propertiesOf: asset),
            AVVideoComposition(asset: asset, applyingCIFiltersWithHandler: filter),
            AVMutableVideoComposition(asset: asset, applyingCIFiltersWithHandler: filter)
        ]
        for composition in compositions {
            #expect(composition.renderSize == CGSize(width: 640, height: 360))
            #expect(abs(composition.frameDuration.seconds - 1.0 / 30) < 0.00001)
            let instruction = try #require(composition.instructions.first as? AVVideoCompositionInstruction)
            let sourceIDs: [NSValue] = instruction.requiredSourceTrackIDs
            let generic: any AVVideoCompositionInstructionProtocol = instruction
            #expect(generic.requiredSourceTrackIDs == sourceIDs)
            #expect(instruction.timeRange == range && sourceIDs.count == 1)
            #expect(validateSynchronously(composition, asset: asset))
        }
        let valid: Bool = await withCheckedContinuation { done in
            fixed.determineValidity(for: asset, timeRange: range, validationDelegate: nil) { result, error in
                done.resume(returning: result && error == nil)
            }
        }
        #expect(valid)
    }

    @Test func editsPreserveColorMetadataAndValidateTrackOwnershipAndTiming() throws {
        let url = try MP4Builder.write(MP4Builder.movie())
        defer { try? FileManager.default.removeItem(at: url) }
        let asset = AVURLAsset(url: url)
        let track = try #require(asset.tracks(withMediaType: .video).first)
        let configuration = AVVideoCompositionLayerInstruction.Configuration(assetTrack: track)
        let layer = AVMutableVideoCompositionLayerInstruction(assetTrack: track)
        #expect(configuration.trackID == layer.trackID)
        let box = CGRect(origin: .zero, size: track.naturalSize)
        let inset = box.insetBy(dx: 20, dy: 10)
        let translation = CGAffineTransform(translationX: 20, y: 10)
        layer.setTransformRamp(fromStart: .identity, toEnd: translation, timeRange: range)
        layer.setCropRectangleRamp(fromStartCropRectangle: box, toEndCropRectangle: inset, timeRange: range)
        var initial = CGAffineTransform.identity, final = CGAffineTransform.identity
        var start = CGRect.zero, end = CGRect.zero, times = CMTimeRange.invalid
        let mid = CMTime(value: 1, timescale: 1)
        let transform = layer.getTransformRamp(for: mid, start: &initial, end: &final, timeRange: &times)
        #expect(transform && initial == .identity && final == translation && times == range)
        let crop = layer.getCropRectangleRamp(for: mid, startCropRectangle: &start, endCropRectangle: &end, timeRange: &times)
        #expect(crop && start == box && end == inset && times == range)
        let instruction = AVMutableVideoCompositionInstruction()
        instruction.timeRange = range
        instruction.layerInstructions = [layer]
        instruction.requiredSourceSampleDataTrackIDs = [NSNumber(value: 7)]
        #expect(instruction.layerInstructions.first === layer && instruction.requiredSourceSampleDataTrackIDs.first?.intValue == 7)
        let composition = AVMutableVideoComposition(propertiesOf: asset)
        composition.instructions = [instruction]
        composition.customVideoCompositorClass = nil
        composition.animationTool = nil
        composition.sourceTrackIDForFrameTiming = track.trackID
        composition.sourceSampleDataTrackIDs = [7]
        composition.colorPrimaries = "ITU_R_709_2"
        composition.colorTransferFunction = "ITU_R_709_2"
        composition.colorYCbCrMatrix = "ITU_R_709_2"
        composition.perFrameHDRDisplayMetadataPolicy = .generate
        let frozen = try #require(composition.copy() as? AVVideoComposition)
        let edit = try #require(frozen.mutableCopy(with: nil) as? AVMutableVideoComposition)
        #expect(frozen.colorPrimaries == edit.colorPrimaries && frozen.colorTransferFunction == edit.colorTransferFunction)
        #expect(frozen.colorYCbCrMatrix == edit.colorYCbCrMatrix && frozen.perFrameHDRDisplayMetadataPolicy == edit.perFrameHDRDisplayMetadataPolicy)
        #expect(frozen.sourceSampleDataTrackIDs == edit.sourceSampleDataTrackIDs && frozen.sourceTrackIDForFrameTiming == edit.sourceTrackIDForFrameTiming)
        #expect(frozen.animationTool == nil && edit.animationTool == nil && frozen.outputBufferDescription == nil)
        #expect(edit.customVideoCompositorClass == nil && edit.instructions.count == 1)
        let validator = VideoEditValidator()
        func valid() -> Bool {
            edit.isValid(for: [track], assetDuration: range.duration, timeRange: range, validationDelegate: validator)
        }
        #expect(valid())
        edit.renderScale = 0.5
        #expect(!valid() && frozen.renderScale == 1)
        edit.renderScale = 1
        edit.instructions = [instruction, instruction]
        #expect(!valid())
        edit.instructions = []
        #expect(!valid())
        let missingTrack = AVMutableVideoCompositionLayerInstruction()
        missingTrack.trackID = 99
        let missing = AVMutableVideoCompositionInstruction()
        missing.timeRange = range
        missing.layerInstructions = [missingTrack]
        edit.instructions = [missing]
        #expect(!valid())
        edit.instructions = [PassthroughInstruction()]
        #expect(valid() && edit.instructions.first?.requiredSourceSampleDataTrackIDs.isEmpty == true)
    }
}
}
