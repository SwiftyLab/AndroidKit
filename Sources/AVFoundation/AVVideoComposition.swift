import Foundation
import CoreGraphics
import CoreMedia

/// What a video composition's instruction says about a stretch of time. AndroidKit's own instructions are
/// `AVVideoCompositionInstruction`s; custom compositors' instructions adopt it too.
public protocol AVVideoCompositionInstructionProtocol: NSObjectProtocol, Sendable {
    var timeRange: CMTimeRange { get }
    var enablePostProcessing: Bool { get }
    var containsTweening: Bool { get }
    var requiredSourceTrackIDs: [NSValue]? { get }
    var passthroughTrackID: CMPersistentTrackID { get }
    var requiredSourceSampleDataTrackIDs: [NSNumber] { get }
}

extension AVVideoCompositionInstructionProtocol {
    /// None, unless the instruction says otherwise.
    public var requiredSourceSampleDataTrackIDs: [NSNumber] { [] }
}

extension AVVideoCompositionInstructionProtocol where Self: AVVideoCompositionInstruction {
    /// The instruction's layers' tracks (`AVVideoCompositionInstruction` declares them non-optional).
    public var requiredSourceTrackIDs: [NSValue]? {
        // Resolve the nonoptional class property before promoting it to the protocol's optional result.
        let tracks: [NSValue] = (self as AVVideoCompositionInstruction).requiredSourceTrackIDs
        return tracks
    }
}

/// Hears about the problems `AVVideoComposition.isValid(for:timeRange:validationDelegate:)` finds; each method
/// returns whether to go on looking (true by default).
public protocol AVVideoCompositionValidationHandling: NSObjectProtocol {
    func videoComposition(_ videoComposition: AVVideoComposition, shouldContinueValidatingAfterFindingInvalidValueForKey key: String) -> Bool
    func videoComposition(_ videoComposition: AVVideoComposition, shouldContinueValidatingAfterFindingEmptyTimeRange timeRange: CMTimeRange) -> Bool
    func videoComposition(_ videoComposition: AVVideoComposition,
                          shouldContinueValidatingAfterFindingInvalidTimeRangeIn videoCompositionInstruction: any AVVideoCompositionInstructionProtocol) -> Bool
    func videoComposition(_ videoComposition: AVVideoComposition,
                          shouldContinueValidatingAfterFindingInvalidTrackIDIn videoCompositionInstruction: any AVVideoCompositionInstructionProtocol,
                          layerInstruction: AVVideoCompositionLayerInstruction, asset: AVAsset) -> Bool
}

extension AVVideoCompositionValidationHandling {
    public func videoComposition(_ videoComposition: AVVideoComposition, shouldContinueValidatingAfterFindingInvalidValueForKey key: String) -> Bool { true }
    public func videoComposition(_ videoComposition: AVVideoComposition, shouldContinueValidatingAfterFindingEmptyTimeRange timeRange: CMTimeRange) -> Bool { true }
    public func videoComposition(_ videoComposition: AVVideoComposition,
                                 shouldContinueValidatingAfterFindingInvalidTimeRangeIn videoCompositionInstruction: any AVVideoCompositionInstructionProtocol) -> Bool { true }
    public func videoComposition(_ videoComposition: AVVideoComposition,
                                 shouldContinueValidatingAfterFindingInvalidTrackIDIn videoCompositionInstruction: any AVVideoCompositionInstructionProtocol,
                                 layerInstruction: AVVideoCompositionLayerInstruction, asset: AVAsset) -> Bool { true }
}

/// How to draw an asset's video tracks into frames: the frames' size and rate and, per stretch of time, which
/// tracks go on top with what transform, opacity and crop. `AVAssetImageGenerator` draws its frames through it.
open class AVVideoComposition: NSObject, NSCopying, NSMutableCopying, @unchecked Sendable {
    public struct PerFrameHDRDisplayMetadataPolicy: RawRepresentable, Hashable, Sendable {
        public var rawValue: String
        public init(rawValue: String) { self.rawValue = rawValue }
        public static let propagate = PerFrameHDRDisplayMetadataPolicy(rawValue: "PerFrameHDRDisplayMetadataPolicy_Propagate")
        public static let generate = PerFrameHDRDisplayMetadataPolicy(rawValue: "PerFrameHDRDisplayMetadataPolicy_Generate")
    }

    /// A composition's settings, for `init(configuration:)`.
    public struct Configuration: @unchecked Sendable {
        public var animationTool: AVVideoCompositionCoreAnimationTool?
        public var colorPrimaries: String?
        public var colorTransferFunction: String?
        public var colorYCbCrMatrix: String?
        public var customVideoCompositorClass: (any AVVideoCompositing.Type)?
        public var frameDuration: CMTime
        public var instructions: [any AVVideoCompositionInstructionProtocol]
        public var outputBufferDescription: [[CMTag]]?
        public var perFrameHDRDisplayMetadataPolicy: PerFrameHDRDisplayMetadataPolicy
        public var renderScale: Float
        public var renderSize: CGSize
        public var sourceSampleDataTrackIDs: [CMPersistentTrackID]
        public var sourceTrackIDForFrameTiming: CMPersistentTrackID
        @available(Android, unavailable, message: "Not available on Android: Spatial video and audio capture need Apple's stereo capture pipeline, which Android doesn't have")
        public var spatialVideoConfigurations: [AVSpatialVideoConfiguration] {
            get { [] }
            set {}
        }

        public init(animationTool: AVVideoCompositionCoreAnimationTool? = nil, colorPrimaries: String? = nil, colorTransferFunction: String? = nil,
                    colorYCbCrMatrix: String? = nil, customVideoCompositorClass: (any AVVideoCompositing.Type)? = nil, frameDuration: CMTime = .zero,
                    instructions: [any AVVideoCompositionInstructionProtocol] = [], outputBufferDescription: [[CMTag]]? = nil,
                    perFrameHDRDisplayMetadataPolicy: PerFrameHDRDisplayMetadataPolicy = .propagate, renderScale: Float = 1.0,
                    renderSize: CGSize = .zero, sourceSampleDataTrackIDs: [CMPersistentTrackID] = [], sourceTrackIDForFrameTiming: Int32 = .zero) {
            self.animationTool = animationTool
            self.colorPrimaries = colorPrimaries
            self.colorTransferFunction = colorTransferFunction
            self.colorYCbCrMatrix = colorYCbCrMatrix
            self.customVideoCompositorClass = customVideoCompositorClass
            self.frameDuration = frameDuration
            self.instructions = instructions
            self.outputBufferDescription = outputBufferDescription
            self.perFrameHDRDisplayMetadataPolicy = perFrameHDRDisplayMetadataPolicy
            self.renderScale = renderScale
            self.renderSize = renderSize
            self.sourceSampleDataTrackIDs = sourceSampleDataTrackIDs
            self.sourceTrackIDForFrameTiming = sourceTrackIDForFrameTiming
        }

        @available(Android, unavailable, message: "Not available on Android: Spatial video and audio capture need Apple's stereo capture pipeline, which Android doesn't have")
        public init(animationTool: AVVideoCompositionCoreAnimationTool? = nil, colorPrimaries: String? = nil, colorTransferFunction: String? = nil,
                    colorYCbCrMatrix: String? = nil, customVideoCompositorClass: (any AVVideoCompositing.Type)? = nil, frameDuration: CMTime = .zero,
                    instructions: [any AVVideoCompositionInstructionProtocol] = [], outputBufferDescription: [[CMTag]]? = nil,
                    perFrameHDRDisplayMetadataPolicy: PerFrameHDRDisplayMetadataPolicy = .propagate, renderScale: Float = 1.0,
                    renderSize: CGSize = .zero, sourceSampleDataTrackIDs: [CMPersistentTrackID] = [], sourceTrackIDForFrameTiming: Int32 = .zero,
                    spatialVideoConfigurations: [AVSpatialVideoConfiguration]) {
            fatalError("Spatial video configurations aren't available on Android")
        }

        /// The settings that show the asset's video as it is: its video tracks' size (after their transforms) and
        /// frame rate, and one instruction over its whole duration.
        public init(for asset: AVAsset, prototypeInstruction: AVVideoCompositionInstruction? = nil) async throws {
            let info = try await asset._loadInfo()
            self = AVVideoComposition._configuration(for: asset, info: info, prototype: prototypeInstruction)
        }
    }

    var _c: Configuration
    /// The handler of a composition made with `init(asset:applyingCIFiltersWithHandler:)`.
    var _filterHandler: (@Sendable (AVAsynchronousCIImageFilteringRequest) -> Void)?

    /// An empty composition: no instructions, an invalid frame duration and a zero render size, as on iOS.
    public override init() {
        _c = Configuration(frameDuration: .invalid)
        super.init()
    }

    init(_configuration configuration: Configuration) {
        _c = configuration
        super.init()
    }

    public convenience init(configuration: Configuration) { self.init(_configuration: configuration) }

    @available(*, deprecated, message: "Use videoComposition(withPropertiesOf:) instead")
    public convenience init(propertiesOf asset: AVAsset) {
        self.init(_configuration: AVVideoComposition._configuration(for: asset, info: asset._infoNow() ?? _AssetInfo(), prototype: nil))
    }

    @available(*, deprecated, message: "Use videoComposition(withPropertiesOf:) instead")
    public convenience init(propertiesOfAsset asset: AVAsset) { self.init(propertiesOf: asset) }

    /// A composition whose frames are the asset's video run through the handler, which gets each frame as a
    /// `CIImage` and finishes with the filtered one.
    @available(*, deprecated, message: "Use videoComposition(with:applyingCIFiltersWithHandler:) instead")
    public convenience init(asset: AVAsset, applyingCIFiltersWithHandler applier: @escaping @Sendable (AVAsynchronousCIImageFilteringRequest) -> Void) {
        self.init(propertiesOf: asset)
        _filterHandler = applier
    }

    open class func videoComposition(withPropertiesOf asset: AVAsset) async throws -> AVVideoComposition {
        AVVideoComposition(_configuration: try await Configuration(for: asset))
    }

    open class func videoComposition(withPropertiesOf asset: AVAsset, completionHandler: @escaping @Sendable (AVVideoComposition?, (any Error)?) -> Void) {
        AVAsset._complete({ try await self.videoComposition(withPropertiesOf: asset) }, completionHandler)
    }

    open class func videoComposition(with asset: AVAsset, applyingCIFiltersWithHandler applier: @escaping @Sendable (AVAsynchronousCIImageFilteringRequest) -> Void) async throws -> AVVideoComposition {
        let composition = AVVideoComposition(_configuration: try await Configuration(for: asset))
        composition._filterHandler = applier
        return composition
    }

    open class func videoComposition(with asset: AVAsset, applyingCIFiltersWithHandler applier: @escaping @Sendable (AVAsynchronousCIImageFilteringRequest) -> Void,
                                     completionHandler: @escaping @Sendable (AVVideoComposition?, (any Error)?) -> Void) {
        AVAsset._complete({ try await self.videoComposition(with: asset, applyingCIFiltersWithHandler: applier) }, completionHandler)
    }

    static func _configuration(for asset: AVAsset, info: _AssetInfo, prototype: AVVideoCompositionInstruction?) -> Configuration {
        let video = info.tracks.filter { $0.mediaType == .video && $0.isEnabled }
        var size = CGSize.zero
        for track in video {
            let box = CGRect(origin: .zero, size: track.naturalSize).applying(track.preferredTransform)
            size.width = max(size.width, abs(box.width).rounded())
            size.height = max(size.height, abs(box.height).rounded())
        }
        let rate = video.map(\.nominalFrameRate).max() ?? 0
        var frameDuration = CMTime(value: 1, timescale: 30)
        if let minimum = video.compactMap({ $0.minFrameDuration.isNumeric && $0.minFrameDuration > .zero ? $0.minFrameDuration : nil }).min() {
            frameDuration = minimum
        } else if rate > 0 {
            frameDuration = CMTime(value: 1, timescale: CMTimeScale(rate.rounded()))
        }
        var configuration = Configuration(frameDuration: frameDuration, renderSize: size)
        let duration = info.duration.isNumeric ? info.duration : .zero
        let layers = video.map { track -> AVVideoCompositionLayerInstruction in
            var c = AVVideoCompositionLayerInstruction.Configuration(trackID: track.trackID)
            c.setTransform(track.preferredTransform, at: .zero)
            return AVVideoCompositionLayerInstruction(configuration: c)
        }
        let instruction = AVVideoCompositionInstruction(configuration: .init(
            backgroundColor: prototype?.backgroundColor, enablePostProcessing: prototype?.enablePostProcessing ?? true,
            layerInstructions: layers, requiredSourceSampleDataTrackIDs: [], timeRange: CMTimeRange(start: .zero, duration: duration)))
        configuration.instructions = duration > .zero ? [instruction] : []
        return configuration
    }

    open var customVideoCompositorClass: (any AVVideoCompositing.Type)? { _c.customVideoCompositorClass }
    open var frameDuration: CMTime { _c.frameDuration }
    open var sourceTrackIDForFrameTiming: CMPersistentTrackID { _c.sourceTrackIDForFrameTiming }
    open var renderSize: CGSize { _c.renderSize }
    open var renderScale: Float { _c.renderScale }
    open var instructions: [any AVVideoCompositionInstructionProtocol] { _c.instructions }
    open var animationTool: AVVideoCompositionCoreAnimationTool? { _c.animationTool }
    open var sourceSampleDataTrackIDs: [CMPersistentTrackID] { _c.sourceSampleDataTrackIDs }
    open var colorPrimaries: String? { _c.colorPrimaries }
    open var colorYCbCrMatrix: String? { _c.colorYCbCrMatrix }
    open var colorTransferFunction: String? { _c.colorTransferFunction }
    open var perFrameHDRDisplayMetadataPolicy: PerFrameHDRDisplayMetadataPolicy { _c.perFrameHDRDisplayMetadataPolicy }
    public var outputBufferDescription: [[CMTag]]? { _c.outputBufferDescription }
    @available(Android, unavailable, message: "Not available on Android: Spatial video and audio capture need Apple's stereo capture pipeline, which Android doesn't have")
    public var spatialVideoConfigurations: [AVSpatialVideoConfiguration] { [] }

    open func copy(with zone: NSZone? = nil) -> Any {
        let copy = AVVideoComposition(_configuration: _c)
        copy._filterHandler = _filterHandler
        return copy
    }

    open func mutableCopy(with zone: NSZone? = nil) -> Any {
        let copy = AVMutableVideoComposition(_configuration: _c)
        copy._filterHandler = _filterHandler
        return copy
    }

    // MARK: Validation

    /// Whether the composition can render the asset's time range: a positive frame duration and render size,
    /// instructions in time order that neither overlap nor leave gaps and cover the range, and layer instructions
    /// that name the asset's video tracks.
    open func isValid(for tracks: [AVAssetTrack], assetDuration duration: CMTime, timeRange: CMTimeRange,
                      validationDelegate: (any AVVideoCompositionValidationHandling)?) -> Bool {
        _validate(trackIDs: Set(tracks.filter { $0.mediaType == .video }.map(\.trackID)), asset: tracks.first?.asset, duration: duration,
                  timeRange: timeRange, delegate: validationDelegate)
    }

    @available(*, deprecated, message: "Use isValid(for:assetDuration:timeRange:validationDelegate:) instead")
    open func isValid(for asset: AVAsset?, timeRange: CMTimeRange, validationDelegate: (any AVVideoCompositionValidationHandling)?) -> Bool {
        let tracks = asset?._tracks() ?? []
        return _validate(trackIDs: asset == nil ? nil : Set(tracks.filter { $0.mediaType == .video }.map(\.trackID)), asset: asset,
                         duration: asset?.duration ?? .invalid, timeRange: timeRange, delegate: validationDelegate)
    }

    @available(*, deprecated, message: "Use isValid(for:assetDuration:timeRange:validationDelegate:) instead")
    open func isValid(for asset: AVAsset?, timeRange: CMTimeRange, validationDelegate: (any AVVideoCompositionValidationHandling)?) async throws -> Bool {
        guard let asset else { return _validate(trackIDs: nil, asset: nil, duration: .invalid, timeRange: timeRange, delegate: validationDelegate) }
        let info = try await asset._loadInfo()
        return _validate(trackIDs: Set(info.tracks.filter { $0.mediaType == .video }.map(\.trackID)), asset: asset, duration: info.duration,
                         timeRange: timeRange, delegate: validationDelegate)
    }

    @available(*, deprecated, message: "Use isValid(for:assetDuration:timeRange:validationDelegate:) instead")
    open func determineValidity(for asset: AVAsset?, timeRange: CMTimeRange, validationDelegate: (any AVVideoCompositionValidationHandling)?,
                                completionHandler: @escaping @Sendable (Bool, (any Error)?) -> Void) {
        nonisolated(unsafe) let delegate = validationDelegate
        Task {
            do { completionHandler(try await self.isValid(for: asset, timeRange: timeRange, validationDelegate: delegate), nil) } catch { completionHandler(false, error) }
        }
    }

    private func _validate(trackIDs: Set<CMPersistentTrackID>?, asset: AVAsset?, duration: CMTime, timeRange: CMTimeRange,
                           delegate: (any AVVideoCompositionValidationHandling)?) -> Bool {
        var valid = true
        func report(_ keepGoing: Bool) -> Bool {
            valid = false
            return keepGoing
        }
        if !(frameDuration.isNumeric && frameDuration > .zero), !report(delegate?.videoComposition(self, shouldContinueValidatingAfterFindingInvalidValueForKey: "frameDuration") ?? false) { return false }
        if !(renderSize.width > 0 && renderSize.height > 0), !report(delegate?.videoComposition(self, shouldContinueValidatingAfterFindingInvalidValueForKey: "renderSize") ?? false) { return false }
        if customVideoCompositorClass == nil, renderScale != 1, !report(delegate?.videoComposition(self, shouldContinueValidatingAfterFindingInvalidValueForKey: "renderScale") ?? false) { return false }
        var end = CMTime.zero
        let wanted = timeRange.duration.isNumeric ? timeRange : CMTimeRange(start: .zero, duration: duration.isNumeric ? duration : .zero)
        for instruction in instructions {
            let range = instruction.timeRange
            if !(range.isValid && range.start.isNumeric && range.duration.isNumeric) || range.start < .zero {
                if !report(delegate?.videoComposition(self, shouldContinueValidatingAfterFindingInvalidTimeRangeIn: instruction) ?? false) { return false }
                continue
            }
            if range.start > end {
                let gap = CMTimeRange(start: end, end: range.start)
                if !report(delegate?.videoComposition(self, shouldContinueValidatingAfterFindingEmptyTimeRange: gap) ?? false) { return false }
            } else if range.start < end {
                if !report(delegate?.videoComposition(self, shouldContinueValidatingAfterFindingInvalidTimeRangeIn: instruction) ?? false) { return false }
            }
            end = CMTimeMaximum(end, range.end)
            if let trackIDs, let asset, let ours = instruction as? AVVideoCompositionInstruction {
                for layer in ours.layerInstructions where !trackIDs.contains(layer.trackID) {
                    if !report(delegate?.videoComposition(self, shouldContinueValidatingAfterFindingInvalidTrackIDIn: instruction,
                                                          layerInstruction: layer, asset: asset) ?? false) { return false }
                }
            }
        }
        if wanted.duration > .zero, end < wanted.end {
            let gap = CMTimeRange(start: end, end: wanted.end)
            if !report(delegate?.videoComposition(self, shouldContinueValidatingAfterFindingEmptyTimeRange: gap) ?? false) { return false }
        }
        return valid
    }

    // MARK: Drawing

    /// The instruction for a time.
    func _instruction(at time: CMTime) -> (any AVVideoCompositionInstructionProtocol)? {
        instructions.first { CMTimeRangeContainsTime($0.timeRange, time: time) } ?? instructions.last { $0.timeRange.end == time }
    }

    /// Draws a frame of the composition: the background, then the frames of the tracks the instruction names that
    /// `frames` has (bottom layer instruction first), each with its transform, opacity and crop at the time.
    func _render(at time: CMTime, frames: [CMPersistentTrackID: CGImage]) -> CGImage? {
        let scale = CGFloat(renderScale > 0 ? renderScale : 1)
        let width = Int((renderSize.width * scale).rounded()), height = Int((renderSize.height * scale).rounded())
        guard width > 0, height > 0,
              let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                                      space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        let instruction = _instruction(at: time) as? AVVideoCompositionInstruction
        context.setFillColor(instruction?.backgroundColor ?? CGColor(red: 0, green: 0, blue: 0, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        // Core Graphics draws from the bottom left; the composition's coordinates start at the top left.
        context.translateBy(x: 0, y: CGFloat(height))
        context.scaleBy(x: scale, y: -scale)
        let layers = instruction?.layerInstructions ?? frames.keys.sorted().map { id in
            AVVideoCompositionLayerInstruction(configuration: .init(trackID: id))
        }
        for layer in layers.reversed() {
            guard let frame = frames[layer.trackID] else { continue }
            let opacity = layer._opacity(at: time)
            guard opacity > 0 else { continue }
            context.saveGState()
            context.setAlpha(CGFloat(opacity))
            context.concatenate(layer._transform(at: time))
            let full = CGRect(x: 0, y: 0, width: frame.width, height: frame.height)
            let crop = layer._crop(at: time)?.intersection(full) ?? full
            if !crop.isNull, !crop.isEmpty {
                context.clip(to: crop)
                // Flip the frame back upright within its own rectangle.
                context.translateBy(x: 0, y: full.height)
                context.scaleBy(x: 1, y: -1)
                context.draw(frame, in: full)
            }
            context.restoreGState()
        }
        return context.makeImage()
    }
}

open class AVMutableVideoComposition: AVVideoComposition, @unchecked Sendable {
    @available(*, deprecated, message: "Use videoComposition(withPropertiesOf:) instead")
    public convenience init(propertiesOf asset: AVAsset) {
        self.init(_configuration: AVVideoComposition._configuration(for: asset, info: asset._infoNow() ?? _AssetInfo(), prototype: nil))
    }

    @available(*, deprecated, message: "Use videoComposition(withPropertiesOf:prototypeInstruction:) instead")
    public convenience init(propertiesOf asset: AVAsset, prototypeInstruction: AVVideoCompositionInstruction) {
        self.init(_configuration: AVVideoComposition._configuration(for: asset, info: asset._infoNow() ?? _AssetInfo(), prototype: prototypeInstruction))
    }

    @available(*, deprecated, message: "Use videoComposition(withPropertiesOf:prototypeInstruction:) instead")
    public convenience init(propertiesOfAsset asset: AVAsset, prototypeInstruction: AVVideoCompositionInstruction) {
        self.init(propertiesOf: asset, prototypeInstruction: prototypeInstruction)
    }

    @available(*, deprecated, message: "Use videoComposition(with:applyingCIFiltersWithHandler:) instead")
    public convenience init(asset: AVAsset, applyingCIFiltersWithHandler applier: @escaping @Sendable (AVAsynchronousCIImageFilteringRequest) -> Void) {
        self.init(propertiesOf: asset)
        _filterHandler = applier
    }

    open override class func videoComposition(withPropertiesOf asset: AVAsset) async throws -> AVMutableVideoComposition {
        AVMutableVideoComposition(_configuration: try await Configuration(for: asset))
    }

    open override class func videoComposition(withPropertiesOf asset: AVAsset,
                                              completionHandler: @escaping @Sendable (AVMutableVideoComposition?, (any Error)?) -> Void) {
        AVAsset._complete({ try await self.videoComposition(withPropertiesOf: asset) }, completionHandler)
    }

    open class func videoComposition(withPropertiesOf asset: AVAsset, prototypeInstruction: AVVideoCompositionInstruction) async throws -> AVMutableVideoComposition {
        AVMutableVideoComposition(_configuration: try await Configuration(for: asset, prototypeInstruction: prototypeInstruction))
    }

    open class func videoComposition(withPropertiesOf asset: AVAsset, prototypeInstruction: AVVideoCompositionInstruction,
                                     completionHandler: @escaping @Sendable (AVMutableVideoComposition?, (any Error)?) -> Void) {
        AVAsset._complete({ try await self.videoComposition(withPropertiesOf: asset, prototypeInstruction: prototypeInstruction) }, completionHandler)
    }

    open override class func videoComposition(with asset: AVAsset, applyingCIFiltersWithHandler applier: @escaping @Sendable (AVAsynchronousCIImageFilteringRequest) -> Void) async throws -> AVMutableVideoComposition {
        let composition = AVMutableVideoComposition(_configuration: try await Configuration(for: asset))
        composition._filterHandler = applier
        return composition
    }

    open override class func videoComposition(with asset: AVAsset, applyingCIFiltersWithHandler applier: @escaping @Sendable (AVAsynchronousCIImageFilteringRequest) -> Void,
                                              completionHandler: @escaping @Sendable (AVMutableVideoComposition?, (any Error)?) -> Void) {
        AVAsset._complete({ try await self.videoComposition(with: asset, applyingCIFiltersWithHandler: applier) }, completionHandler)
    }

    open override var customVideoCompositorClass: (any AVVideoCompositing.Type)? {
        get { _c.customVideoCompositorClass }
        set { _c.customVideoCompositorClass = newValue }
    }
    open override var frameDuration: CMTime {
        get { _c.frameDuration }
        set { _c.frameDuration = newValue }
    }
    open override var sourceTrackIDForFrameTiming: CMPersistentTrackID {
        get { _c.sourceTrackIDForFrameTiming }
        set { _c.sourceTrackIDForFrameTiming = newValue }
    }
    open override var renderSize: CGSize {
        get { _c.renderSize }
        set { _c.renderSize = newValue }
    }
    open override var renderScale: Float {
        get { _c.renderScale }
        set { _c.renderScale = newValue }
    }
    open override var instructions: [any AVVideoCompositionInstructionProtocol] {
        get { _c.instructions }
        set { _c.instructions = newValue }
    }
    open override var animationTool: AVVideoCompositionCoreAnimationTool? {
        get { _c.animationTool }
        set { _c.animationTool = newValue }
    }
    open override var sourceSampleDataTrackIDs: [CMPersistentTrackID] {
        get { _c.sourceSampleDataTrackIDs }
        set { _c.sourceSampleDataTrackIDs = newValue }
    }
    open override var colorPrimaries: String? {
        get { _c.colorPrimaries }
        set { _c.colorPrimaries = newValue }
    }
    open override var colorYCbCrMatrix: String? {
        get { _c.colorYCbCrMatrix }
        set { _c.colorYCbCrMatrix = newValue }
    }
    open override var colorTransferFunction: String? {
        get { _c.colorTransferFunction }
        set { _c.colorTransferFunction = newValue }
    }
    open override var perFrameHDRDisplayMetadataPolicy: PerFrameHDRDisplayMetadataPolicy {
        get { _c.perFrameHDRDisplayMetadataPolicy }
        set { _c.perFrameHDRDisplayMetadataPolicy = newValue }
    }
}

/// What a composition draws over a stretch of time.
open class AVVideoCompositionInstruction: NSObject, AVVideoCompositionInstructionProtocol, NSSecureCoding, NSCopying, NSMutableCopying, @unchecked Sendable {
    public struct Configuration: @unchecked Sendable {
        public var backgroundColor: CGColor?
        public var enablePostProcessing: Bool
        public var layerInstructions: [AVVideoCompositionLayerInstruction]
        public var requiredSourceSampleDataTrackIDs: [CMPersistentTrackID]
        public var timeRange: CMTimeRange

        public init(backgroundColor: CGColor? = nil, enablePostProcessing: Bool = true, layerInstructions: [AVVideoCompositionLayerInstruction] = [],
                    requiredSourceSampleDataTrackIDs: [CMPersistentTrackID] = [], timeRange: CMTimeRange = .zero) {
            self.backgroundColor = backgroundColor
            self.enablePostProcessing = enablePostProcessing
            self.layerInstructions = layerInstructions
            self.requiredSourceSampleDataTrackIDs = requiredSourceSampleDataTrackIDs
            self.timeRange = timeRange
        }
    }

    var _c: Configuration

    /// An instruction with an invalid time range and no layers, as on iOS.
    public override init() {
        _c = Configuration(timeRange: CMTimeRange(start: .invalid, duration: .invalid))
        super.init()
    }

    public convenience init(configuration: Configuration) {
        self.init()
        _c = configuration
    }

    open var timeRange: CMTimeRange { _c.timeRange }
    open var backgroundColor: CGColor? { _c.backgroundColor }
    open var layerInstructions: [AVVideoCompositionLayerInstruction] { _c.layerInstructions }
    open var enablePostProcessing: Bool { _c.enablePostProcessing }
    /// Whether any layer has a transform, opacity or crop set.
    open var containsTweening: Bool {
        _c.layerInstructions.contains { !$0._c.transforms.isEmpty || !$0._c.opacities.isEmpty || !$0._c.crops.isEmpty }
    }
    open var requiredSourceTrackIDs: [NSValue] { _c.layerInstructions.map { NSNumber(value: $0.trackID) } }
    /// The one track shown as it is, when the instruction only shows that track untransformed; else
    /// `kCMPersistentTrackID_Invalid`.
    open var passthroughTrackID: CMPersistentTrackID {
        guard _c.layerInstructions.count == 1, let only = _c.layerInstructions.first, !containsTweening || only._isIdentity else { return 0 }
        return only.trackID
    }
    open var requiredSourceSampleDataTrackIDs: [NSNumber] { _c.requiredSourceSampleDataTrackIDs.map { NSNumber(value: $0) } }

    open func copy(with zone: NSZone? = nil) -> Any { AVVideoCompositionInstruction(configuration: _c) }
    open func mutableCopy(with zone: NSZone? = nil) -> Any {
        let copy = AVMutableVideoCompositionInstruction()
        copy._c = _c
        return copy
    }

    open class var supportsSecureCoding: Bool { true }

    open func encode(with coder: NSCoder) {
        coder.encode(_c.timeRange, forKey: "timeRange")
        coder.encode(_c.enablePostProcessing, forKey: "enablePostProcessing")
        coder.encode(_c.layerInstructions as NSArray, forKey: "layerInstructions")
        coder.encode(_c.requiredSourceSampleDataTrackIDs.map { NSNumber(value: $0) } as NSArray, forKey: "requiredSourceSampleDataTrackIDs")
        if let color = _c.backgroundColor?.components { coder.encode(color.map { NSNumber(value: Double($0)) } as NSArray, forKey: "backgroundColor") }
    }

    public required init?(coder: NSCoder) {
        _c = Configuration()
        _c.timeRange = coder.decodeTimeRange(forKey: "timeRange")
        _c.enablePostProcessing = coder.containsValue(forKey: "enablePostProcessing") ? coder.decodeBool(forKey: "enablePostProcessing") : true
        _c.layerInstructions = (coder.decodeObject(forKey: "layerInstructions") as? [AVVideoCompositionLayerInstruction]) ?? []
        _c.requiredSourceSampleDataTrackIDs = ((coder.decodeObject(forKey: "requiredSourceSampleDataTrackIDs") as? [NSNumber]) ?? []).map(\.int32Value)
        if let parts = coder.decodeObject(forKey: "backgroundColor") as? [NSNumber], parts.count == 4 {
            _c.backgroundColor = CGColor(red: CGFloat(parts[0].doubleValue), green: CGFloat(parts[1].doubleValue), blue: CGFloat(parts[2].doubleValue),
                                         alpha: CGFloat(parts[3].doubleValue))
        }
        super.init()
    }
}

@available(*, deprecated, message: "Use AVVideoCompositionInstruction.Configuration instead")
open class AVMutableVideoCompositionInstruction: AVVideoCompositionInstruction, @unchecked Sendable {
    open override var timeRange: CMTimeRange {
        get { _c.timeRange }
        set { _c.timeRange = newValue }
    }
    open override var backgroundColor: CGColor? {
        get { _c.backgroundColor }
        set { _c.backgroundColor = newValue }
    }
    open override var layerInstructions: [AVVideoCompositionLayerInstruction] {
        get { _c.layerInstructions }
        set { _c.layerInstructions = newValue }
    }
    open override var enablePostProcessing: Bool {
        get { _c.enablePostProcessing }
        set { _c.enablePostProcessing = newValue }
    }
    open override var requiredSourceSampleDataTrackIDs: [NSNumber] {
        get { _c.requiredSourceSampleDataTrackIDs.map { NSNumber(value: $0) } }
        set { _c.requiredSourceSampleDataTrackIDs = newValue.map(\.int32Value) }
    }
}

/// A layer instruction's ramp, for keeping them in order.
protocol _Ramp {
    var timeRange: CMTimeRange { get set }
    var _isHeld: Bool { get }
}

/// How one track is drawn: its transform, opacity and crop rectangle over time, each set at a time (holding until
/// the next) or ramped linearly over a time range.
open class AVVideoCompositionLayerInstruction: NSObject, NSSecureCoding, NSCopying, NSMutableCopying, @unchecked Sendable {
    public struct TransformRamp: _Ramp, Equatable, @unchecked Sendable {
        public var timeRange: CMTimeRange
        public var start: CGAffineTransform
        public var end: CGAffineTransform
        /// Set at a time rather than ramped: it lasts until the next ramp.
        var _isHeld = false
        public init(timeRange: CMTimeRange, start: CGAffineTransform, end: CGAffineTransform) {
            self.timeRange = timeRange
            self.start = start
            self.end = end
        }
    }

    public struct OpacityRamp: _Ramp, Equatable, Sendable {
        public var timeRange: CMTimeRange
        public var start: Float
        public var end: Float
        /// Set at a time rather than ramped: it lasts until the next ramp.
        var _isHeld = false
        public init(timeRange: CMTimeRange, start: Float, end: Float) {
            self.timeRange = timeRange
            self.start = start
            self.end = end
        }
    }

    public struct CropRectangleRamp: _Ramp, Equatable, @unchecked Sendable {
        public var timeRange: CMTimeRange
        public var start: CGRect
        public var end: CGRect
        /// Set at a time rather than ramped: it lasts until the next ramp.
        var _isHeld = false
        public init(timeRange: CMTimeRange, start: CGRect, end: CGRect) {
            self.timeRange = timeRange
            self.start = start
            self.end = end
        }
    }

    /// A layer instruction's settings, for `init(configuration:)`.
    public struct Configuration: @unchecked Sendable {
        public var trackID: CMPersistentTrackID
        var transforms: [TransformRamp] = []
        var opacities: [OpacityRamp] = []
        var crops: [CropRectangleRamp] = []

        public init(trackID: CMPersistentTrackID = .zero) { self.trackID = trackID }

        public init(assetTrack: AVAssetTrack) { trackID = assetTrack.trackID }

        /// Ramps are kept in time order; one that starts where another does replaces it. A value set at a time is a
        /// ramp to positive infinity, which the next ramp cuts short.
        private static func insert<R: _Ramp>(_ ramp: R, _ list: inout [R]) {
            list.removeAll { $0.timeRange.start == ramp.timeRange.start }
            list.append(ramp)
            list.sort { $0.timeRange.start < $1.timeRange.start }
            for i in list.indices where list[i]._isHeld {
                let next = i + 1 < list.count ? list[i + 1].timeRange.start : nil
                list[i].timeRange = CMTimeRange(start: list[i].timeRange.start, duration: next.map { CMTimeSubtract($0, list[i].timeRange.start) } ?? .positiveInfinity)
            }
        }

        public mutating func setTransform(_ transform: CGAffineTransform, at time: CMTime) {
            var ramp = TransformRamp(timeRange: CMTimeRange(start: time, duration: .positiveInfinity), start: transform, end: transform)
            ramp._isHeld = true
            Self.insert(ramp, &transforms)
        }

        public mutating func addTransformRamp(_ ramp: TransformRamp) { Self.insert(ramp, &transforms) }

        public mutating func setOpacity(_ opacity: Float, at time: CMTime) {
            var ramp = OpacityRamp(timeRange: CMTimeRange(start: time, duration: .positiveInfinity), start: opacity, end: opacity)
            ramp._isHeld = true
            Self.insert(ramp, &opacities)
        }

        public mutating func addOpacityRamp(_ ramp: OpacityRamp) { Self.insert(ramp, &opacities) }

        public mutating func setCropRectangle(_ rect: CGRect, at time: CMTime) {
            var ramp = CropRectangleRamp(timeRange: CMTimeRange(start: time, duration: .positiveInfinity), start: rect, end: rect)
            ramp._isHeld = true
            Self.insert(ramp, &crops)
        }

        public mutating func addCropRectangleRamp(_ ramp: CropRectangleRamp) { Self.insert(ramp, &crops) }

        /// The ramp for a time: the one whose range holds it, the first before the first ramp, else the last
        /// before it (whose end value holds).
        static func ramp<R: _Ramp>(_ list: [R], at time: CMTime) -> R? {
            guard let first = list.first else { return nil }
            if time < first.timeRange.start { return first }
            return list.last { $0.timeRange.start <= time }
        }

        /// Whether a time is within the ramps (not after the last one ends).
        static func covers<R: _Ramp>(_ list: [R], _ time: CMTime) -> Bool {
            guard let last = list.last else { return false }
            return !(last.timeRange.duration.isNumeric && time > last.timeRange.end)
        }

        public func transformRamp(at time: CMTime) -> TransformRamp? { Self.ramp(transforms, at: time) }
        public func opacityRamp(at time: CMTime) -> OpacityRamp? { Self.ramp(opacities, at: time) }
        public func cropRectangleRamp(at time: CMTime) -> CropRectangleRamp? { Self.ramp(crops, at: time) }
    }

    var _c: Configuration

    public override init() {
        _c = Configuration()
        super.init()
    }

    public convenience init(configuration: Configuration) {
        self.init()
        _c = configuration
    }

    open var trackID: CMPersistentTrackID { _c.trackID }

    public func transformRamp(at time: CMTime) -> TransformRamp? { _c.transformRamp(at: time) }
    public func opacityRamp(at time: CMTime) -> OpacityRamp? { _c.opacityRamp(at: time) }
    public func cropRectangleRamp(at time: CMTime) -> CropRectangleRamp? { _c.cropRectangleRamp(at: time) }

    /// The ramp for the time, its ends and range: the first ramp for a time before it, the last for a time past
    /// it. False when the time is past the end of the last ramp (or there are none).
    open func getTransformRamp(for time: CMTime, start startTransform: UnsafeMutablePointer<CGAffineTransform>?,
                               end endTransform: UnsafeMutablePointer<CGAffineTransform>?, timeRange: UnsafeMutablePointer<CMTimeRange>?) -> Bool {
        guard let ramp = _c.transformRamp(at: time) else { return false }
        startTransform?.pointee = ramp.start
        endTransform?.pointee = ramp.end
        timeRange?.pointee = ramp.timeRange
        return Configuration.covers(_c.transforms, time)
    }

    open func getOpacityRamp(for time: CMTime, startOpacity: UnsafeMutablePointer<Float>?, endOpacity: UnsafeMutablePointer<Float>?,
                             timeRange: UnsafeMutablePointer<CMTimeRange>?) -> Bool {
        guard let ramp = _c.opacityRamp(at: time) else { return false }
        startOpacity?.pointee = ramp.start
        endOpacity?.pointee = ramp.end
        timeRange?.pointee = ramp.timeRange
        return Configuration.covers(_c.opacities, time)
    }

    open func getCropRectangleRamp(for time: CMTime, startCropRectangle: UnsafeMutablePointer<CGRect>?, endCropRectangle: UnsafeMutablePointer<CGRect>?,
                                   timeRange: UnsafeMutablePointer<CMTimeRange>?) -> Bool {
        guard let ramp = _c.cropRectangleRamp(at: time) else { return false }
        startCropRectangle?.pointee = ramp.start
        endCropRectangle?.pointee = ramp.end
        timeRange?.pointee = ramp.timeRange
        return Configuration.covers(_c.crops, time)
    }

    private static func fraction(_ range: CMTimeRange, _ time: CMTime) -> Double {
        if time < range.start { return 0 }
        guard range.duration.isNumeric, range.duration > .zero else { return 1 }
        return min(1, max(0, CMTimeSubtract(time, range.start).seconds / range.duration.seconds))
    }

    func _transform(at time: CMTime) -> CGAffineTransform {
        guard let ramp = _c.transformRamp(at: time) else { return .identity }
        let t = CGFloat(Self.fraction(ramp.timeRange, time))
        let a = ramp.start, b = ramp.end
        return CGAffineTransform(a: a.a + (b.a - a.a) * t, b: a.b + (b.b - a.b) * t, c: a.c + (b.c - a.c) * t, d: a.d + (b.d - a.d) * t,
                                 tx: a.tx + (b.tx - a.tx) * t, ty: a.ty + (b.ty - a.ty) * t)
    }

    func _opacity(at time: CMTime) -> Float {
        guard let ramp = _c.opacityRamp(at: time) else { return 1 }
        return ramp.start + (ramp.end - ramp.start) * Float(Self.fraction(ramp.timeRange, time))
    }

    func _crop(at time: CMTime) -> CGRect? {
        guard let ramp = _c.cropRectangleRamp(at: time) else { return nil }
        let t = CGFloat(Self.fraction(ramp.timeRange, time))
        let a = ramp.start, b = ramp.end
        return CGRect(x: a.minX + (b.minX - a.minX) * t, y: a.minY + (b.minY - a.minY) * t,
                      width: a.width + (b.width - a.width) * t, height: a.height + (b.height - a.height) * t)
    }

    var _isIdentity: Bool {
        _c.transforms.allSatisfy { $0.start.isIdentity && $0.end.isIdentity } && _c.opacities.allSatisfy { $0.start == 1 && $0.end == 1 } && _c.crops.isEmpty
    }

    open func copy(with zone: NSZone? = nil) -> Any { AVVideoCompositionLayerInstruction(configuration: _c) }
    open func mutableCopy(with zone: NSZone? = nil) -> Any {
        let copy = AVMutableVideoCompositionLayerInstruction()
        copy._c = _c
        return copy
    }

    open class var supportsSecureCoding: Bool { true }

    open func encode(with coder: NSCoder) {
        coder.encode(Int(_c.trackID), forKey: "trackID")
        coder.encode(_c.transforms.map { r -> [NSNumber] in
            [r.timeRange.start.seconds, r.timeRange.duration.seconds, r.start.a, r.start.b, r.start.c, r.start.d, r.start.tx, r.start.ty,
             r.end.a, r.end.b, r.end.c, r.end.d, r.end.tx, r.end.ty].map { NSNumber(value: Double($0)) }
        } as NSArray, forKey: "transforms")
        coder.encode(_c.opacities.map { r -> [NSNumber] in
            [r.timeRange.start.seconds, r.timeRange.duration.seconds, Double(r.start), Double(r.end)].map { NSNumber(value: $0) }
        } as NSArray, forKey: "opacities")
        coder.encode(_c.crops.map { r -> [NSNumber] in
            [r.timeRange.start.seconds, r.timeRange.duration.seconds, r.start.minX, r.start.minY, r.start.width, r.start.height,
             r.end.minX, r.end.minY, r.end.width, r.end.height].map { NSNumber(value: Double($0)) }
        } as NSArray, forKey: "crops")
    }

    public required init?(coder: NSCoder) {
        _c = Configuration(trackID: CMPersistentTrackID(truncatingIfNeeded: coder.decodeInteger(forKey: "trackID")))
        func range(_ v: [Double]) -> CMTimeRange {
            CMTimeRange(start: CMTime(seconds: v[0], preferredTimescale: 600), duration: CMTime(seconds: v[1], preferredTimescale: 600))
        }
        for v in ((coder.decodeObject(forKey: "transforms") as? [[NSNumber]]) ?? []).map({ $0.map(\.doubleValue) }) where v.count == 14 {
            _c.transforms.append(TransformRamp(timeRange: range(v), start: CGAffineTransform(a: v[2], b: v[3], c: v[4], d: v[5], tx: v[6], ty: v[7]),
                                               end: CGAffineTransform(a: v[8], b: v[9], c: v[10], d: v[11], tx: v[12], ty: v[13])))
        }
        for v in ((coder.decodeObject(forKey: "opacities") as? [[NSNumber]]) ?? []).map({ $0.map(\.doubleValue) }) where v.count == 4 {
            _c.opacities.append(OpacityRamp(timeRange: range(v), start: Float(v[2]), end: Float(v[3])))
        }
        for v in ((coder.decodeObject(forKey: "crops") as? [[NSNumber]]) ?? []).map({ $0.map(\.doubleValue) }) where v.count == 10 {
            _c.crops.append(CropRectangleRamp(timeRange: range(v), start: CGRect(x: v[2], y: v[3], width: v[4], height: v[5]),
                                              end: CGRect(x: v[6], y: v[7], width: v[8], height: v[9])))
        }
        super.init()
    }
}

@available(*, deprecated, message: "Use AVVideoCompositionLayerInstruction.Configuration instead")
open class AVMutableVideoCompositionLayerInstruction: AVVideoCompositionLayerInstruction, @unchecked Sendable {
    public convenience init(assetTrack track: AVAssetTrack) {
        self.init()
        _c.trackID = track.trackID
    }

    open override var trackID: CMPersistentTrackID {
        get { _c.trackID }
        set { _c.trackID = newValue }
    }

    open func setTransformRamp(fromStart startTransform: CGAffineTransform, toEnd endTransform: CGAffineTransform, timeRange: CMTimeRange) {
        _c.addTransformRamp(TransformRamp(timeRange: timeRange, start: startTransform, end: endTransform))
    }

    open func setTransform(_ transform: CGAffineTransform, at time: CMTime) { _c.setTransform(transform, at: time) }

    open func setOpacityRamp(fromStartOpacity startOpacity: Float, toEndOpacity endOpacity: Float, timeRange: CMTimeRange) {
        _c.addOpacityRamp(OpacityRamp(timeRange: timeRange, start: startOpacity, end: endOpacity))
    }

    open func setOpacity(_ opacity: Float, at time: CMTime) { _c.setOpacity(opacity, at: time) }

    open func setCropRectangleRamp(fromStartCropRectangle startCropRectangle: CGRect, toEndCropRectangle endCropRectangle: CGRect, timeRange: CMTimeRange) {
        _c.addCropRectangleRamp(CropRectangleRamp(timeRange: timeRange, start: startCropRectangle, end: endCropRectangle))
    }

    open func setCropRectangle(_ cropRectangle: CGRect, at time: CMTime) { _c.setCropRectangle(cropRectangle, at: time) }
}
