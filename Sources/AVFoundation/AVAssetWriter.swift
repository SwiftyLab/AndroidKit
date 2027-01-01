import Foundation
import CoreGraphics
import CoreMedia

// AVAssetWriter: sample buffers into a new MP4, M4A, M4V, 3GP or QuickTime movie file (written in Swift), or linear
// PCM into a WAVE, AIFF or CAF file. Samples appended as they are (`outputSettings` nil) are stored unchanged;
// linear PCM is converted in Swift to the settings' layout, and encoded to AAC with Android's MediaCodec.

func _writerError(_ reason: String, code: AVError.Code = .unknown) -> NSError {
    AVError(code, userInfo: [NSLocalizedDescriptionKey: "The operation couldn't be completed", NSLocalizedFailureReasonErrorKey: reason]) as NSError
}

/// Writes media samples into a new file.
open class AVAssetWriter: NSObject, @unchecked Sendable {
    public enum Status: Int, Sendable, Equatable, Hashable {
        case unknown = 0
        case writing = 1
        case completed = 2
        case failed = 3
        case cancelled = 4
    }

    let lock = NSRecursiveLock()
    public let outputURL: URL
    public let outputFileType: AVFileType
    private var _status: Status = .unknown
    private var _error: (any Error)?
    private var _inputs: [AVAssetWriterInput] = []
    private var _groups: [AVAssetWriterInputGroup] = []
    private var _metadata: [AVMetadataItem] = []
    private var _movie: _MovieFile?
    private var _sound: _SoundFileWriter?
    var _sessionStart: CMTime?
    var _sessionEnd: CMTime?

    open var shouldOptimizeForNetworkUse = false
    open var directoryForTemporaryFiles: URL?
    /// Fragments aren't written: the movie header is written once, when the file is finished.
    open var movieFragmentInterval: CMTime = .invalid
    open var overallDurationHint: CMTime = .invalid
    open var movieTimeScale: CMTimeScale = 0
    open weak var delegate: (any AVAssetWriterDelegate)?

    public init(outputURL: URL, fileType outputFileType: AVFileType) throws {
        guard outputURL.isFileURL else {
            throw AVError(.invalidOutputURLPathExtension, userInfo: [NSLocalizedDescriptionKey: "The output URL must be a file URL"])
        }
        guard Self._writableTypes.contains(outputFileType) else {
            throw AVError(.formatUnsupported, userInfo: [NSLocalizedDescriptionKey: "AndroidKit doesn't write \(outputFileType.rawValue) files"])
        }
        self.outputURL = outputURL
        self.outputFileType = outputFileType
        super.init()
    }

    public convenience init(url outputURL: URL, fileType outputFileType: AVFileType) throws {
        try self.init(outputURL: outputURL, fileType: outputFileType)
    }

    @available(*, deprecated, renamed: "init(outputURL:fileType:)")
    public convenience init(URL outputURL: URL, fileType outputFileType: AVFileType) throws {
        try self.init(outputURL: outputURL, fileType: outputFileType)
    }

    static let _writableTypes: Set<AVFileType> = [.mov, .mp4, .m4v, .m4a, .mobile3GPP, .mobile3GPP2, .wav, .aiff, .aifc, .caf]
    var _isSoundFile: Bool { [.wav, .aiff, .aifc, .caf].contains(outputFileType) }

    open var status: Status { lock.withLock { _status } }
    open var error: (any Error)? { lock.withLock { _error } }
    open var inputs: [AVAssetWriterInput] { lock.withLock { _inputs } }
    open var inputGroups: [AVAssetWriterInputGroup] { lock.withLock { _groups } }

    open var metadata: [AVMetadataItem] {
        get { lock.withLock { _metadata } }
        set { lock.withLock { _metadata = newValue } }
    }

    open var availableMediaTypes: [AVMediaType] {
        switch outputFileType {
        case .mov: return [.video, .audio, .text, .closedCaption, .subtitle, .timecode, .metadata]
        case .mp4, .m4v: return [.video, .audio, .text, .subtitle, .metadata]
        case .mobile3GPP, .mobile3GPP2: return [.video, .audio, .text]
        default: return [.audio]
        }
    }

    /// Whether the file type can hold media encoded with the settings (nil: samples as they come).
    open func canApply(outputSettings: [String: Any]?, forMediaType mediaType: AVMediaType) -> Bool {
        guard availableMediaTypes.contains(mediaType) else { return false }
        guard let settings = outputSettings else { return !_isSoundFile }
        switch mediaType {
        case .audio:
            let format = AVAudioFormat.number(settings[AVFormatIDKey]).map { AudioFormatID($0) } ?? kAudioFormatLinearPCM
            if format == kAudioFormatLinearPCM {
                let d = _PCMCodec.format(settings: settings, source: nil)
                if _isSoundFile { return _SoundFileWriter.storedFormat(d, fileType: outputFileType) != nil }
                return outputFileType == .mov && _PCMCodec.isSupported(d)
            }
            return format == kAudioFormatMPEG4AAC && !_isSoundFile
        case .video:
            return settings[AVVideoCodecKey] != nil
        default:
            return false
        }
    }

    open func canAdd(_ input: AVAssetWriterInput) -> Bool {
        lock.withLock {
            _status == .unknown && !_inputs.contains(input) && input._writer == nil
                && canApply(outputSettings: input.outputSettings, forMediaType: input.mediaType)
                || (_status == .unknown && input.outputSettings == nil && _isSoundFile && input.mediaType == .audio && _inputs.isEmpty)
        }
    }

    open func add(_ input: AVAssetWriterInput) {
        lock.withLock {
            precondition(_status == .unknown, "AVAssetWriter: inputs can't be added once writing has started")
            precondition(input._writer == nil, "AVAssetWriter: the input belongs to a writer already")
            precondition(!_isSoundFile || _inputs.isEmpty, "AVAssetWriter: a \(outputFileType.rawValue) file has one audio input")
            input._writer = self
            _inputs.append(input)
        }
    }

    open func canAdd(_ inputGroup: AVAssetWriterInputGroup) -> Bool {
        lock.withLock { _status == .unknown && inputGroup.inputs.allSatisfy { _inputs.contains($0) } && !_isSoundFile }
    }

    open func add(_ inputGroup: AVAssetWriterInputGroup) {
        lock.withLock {
            precondition(_status == .unknown, "AVAssetWriter: input groups can't be added once writing has started")
            _groups.append(inputGroup)
        }
    }

    // MARK: Writing

    /// Creates the file; false (with `error` set) when it can't be written.
    @discardableResult
    open func startWriting() -> Bool {
        do {
            try start()
            return true
        } catch {
            return false
        }
    }

    public func start() throws {
        try lock.withLock {
            guard _status == .unknown else { throw _writerError("The writer has already started", code: .operationNotAllowed) }
            do {
                if FileManager.default.fileExists(atPath: outputURL.path) {
                    throw AVError(.fileAlreadyExists, userInfo: [NSLocalizedDescriptionKey: "The file already exists", NSURLErrorFailingURLErrorKey: outputURL])
                }
                guard !_inputs.isEmpty else { throw _writerError("The writer has no inputs", code: .incorrectlyConfigured) }
                if _isSoundFile {
                    let input = _inputs[0]
                    let source = input.sourceFormatHint?.audioStreamBasicDescription
                    let asked = input.outputSettings.map { _PCMCodec.format(settings: $0, source: source) } ?? source
                    guard let asked, let stored = _SoundFileWriter.storedFormat(asked, fileType: outputFileType) else {
                        throw _writerError("A \(outputFileType.rawValue) file holds linear PCM; give the input linear PCM settings or a linear PCM format hint",
                                           code: .formatUnsupported)
                    }
                    _sound = try _SoundFileWriter(url: outputURL, fileType: outputFileType, format: stored)
                    input._soundFormat = stored
                } else {
                    let movie = try _MovieFile(url: outputURL, fileType: outputFileType)
                    movie.optimizeForNetwork = shouldOptimizeForNetworkUse
                    movie.movieTimescale = movieTimeScale > 0 ? movieTimeScale : 600
                    _movie = movie
                }
                for (i, input) in _inputs.enumerated() { try input._prepare(trackID: UInt32(i + 1)) }
                for (i, group) in _groups.enumerated() {
                    for input in group.inputs {
                        input._alternateGroup = Int16(i + 1)
                        if input !== group.defaultInput && group.defaultInput != nil { input._enabledByGroup = false }
                    }
                }
                _status = .writing
            } catch {
                _status = .failed
                _error = error
                throw error
            }
        }
        for input in inputs { input._writingStarted() }
    }

    /// Where the session's media starts: the file's tracks start here.
    open func startSession(atSourceTime startTime: CMTime) {
        lock.withLock {
            precondition(_status == .writing, "AVAssetWriter: startSession(atSourceTime:) needs startWriting() first")
            precondition(_sessionStart == nil, "AVAssetWriter: the session has already started")
            _sessionStart = startTime
        }
    }

    /// Where the session's media ends: samples after it aren't shown.
    open func endSession(atSourceTime endTime: CMTime) {
        lock.withLock {
            precondition(_sessionStart != nil, "AVAssetWriter: endSession(atSourceTime:) before startSession(atSourceTime:)")
            _sessionEnd = endTime
        }
    }

    /// Abandons the file and deletes it.
    open func cancelWriting() {
        let state: Status = lock.withLock {
            guard _status == .writing || _status == .unknown else { return _status }
            _status = .cancelled
            _movie?.close()
            _sound?.close()
            return .writing
        }
        if state == .writing { try? FileManager.default.removeItem(at: outputURL) }
    }

    open func finishWriting(completionHandler handler: @escaping @Sendable () -> Void) {
        DispatchQueue.global(qos: .userInitiated).async { [self] in
            _finish()
            handler()
        }
    }

    open func finishWriting() async {
        await withCheckedContinuation { (c: CheckedContinuation<Void, Never>) in finishWriting { c.resume() } }
    }

    @available(*, deprecated, message: "Use finishWriting(completionHandler:) instead")
    @discardableResult
    open func finishWriting() -> Bool {
        _finish()
        return status == .completed
    }

    func _finish() {
        lock.withLock {
            guard _status == .writing else { return }
            do {
                for input in _inputs { try input._flush() }
                if let sound = _sound {
                    try sound.finish()
                } else if let movie = _movie {
                    movie.metadata = _metadata
                    // An audio-only movie keeps its audio's timescale, so its edits are exact to the frame.
                    if movieTimeScale <= 0, !_inputs.isEmpty, _inputs.allSatisfy({ $0.mediaType == .audio }), let rate = _inputs.first?._track?.timescale, rate > 0 {
                        movie.movieTimescale = rate
                    }
                    movie.tracks = _inputs.compactMap { $0._track }
                    try movie.finish()
                }
                _status = .completed
            } catch {
                _movie?.close()
                _sound?.close()
                _status = .failed
                _error = error
            }
        }
    }

    func _fail(_ error: any Error) {
        lock.withLock {
            guard _status == .writing else { return }
            _status = .failed
            _error = error
            _movie?.close()
            _sound?.close()
        }
    }

    /// Writes sample data for a track; returns its offset.
    func _write(_ data: Data) throws -> Int64 {
        try lock.withLock {
            if let sound = _sound { try sound.write(data); return 0 }
            guard let movie = _movie else { throw _writerError("The writer isn't writing", code: .operationNotAllowed) }
            return try movie.write(data)
        }
    }

    // MARK: Receivers

    public func inputReceiver(for input: AVAssetWriterInput) -> sending AVAssetWriterInput.SampleBufferReceiver {
        if input._writer == nil { add(input) }
        return AVAssetWriterInput.SampleBufferReceiver(input)
    }

    public func inputReceiverRequestingMultiPass(for input: AVAssetWriterInput) -> sending (AVAssetWriterInput.SampleBufferReceiver, AVAssetWriterInput.MultiPassController) {
        (inputReceiver(for: input), AVAssetWriterInput.MultiPassController())
    }

    public func inputMetadataReceiver(for input: AVAssetWriterInput) -> sending AVAssetWriterInput.MetadataReceiver {
        if input._writer == nil { add(input) }
        return AVAssetWriterInput.MetadataReceiver(AVAssetWriterInputMetadataAdaptor(assetWriterInput: input))
    }

    public func inputMetadataReceiverRequestingMultiPass(for input: AVAssetWriterInput) -> sending (AVAssetWriterInput.MetadataReceiver, AVAssetWriterInput.MultiPassController) {
        (inputMetadataReceiver(for: input), AVAssetWriterInput.MultiPassController())
    }

    public func inputCaptionReceiver(for input: AVAssetWriterInput) -> sending AVAssetWriterInput.CaptionReceiver {
        if input._writer == nil { add(input) }
        return AVAssetWriterInput.CaptionReceiver(AVAssetWriterInputCaptionAdaptor(assetWriterInput: input))
    }

    public func inputCaptionReceiverRequestingMultiPass(for input: AVAssetWriterInput) -> sending (AVAssetWriterInput.CaptionReceiver, AVAssetWriterInput.MultiPassController) {
        (inputCaptionReceiver(for: input), AVAssetWriterInput.MultiPassController())
    }
}

// MARK: - Inputs

/// One track of a writer's file: samples appended in decode order.
open class AVAssetWriterInput: NSObject, @unchecked Sendable {
    public let mediaType: AVMediaType
    public let outputSettings: [String: Any]?
    public let sourceFormatHint: CMFormatDescription?
    weak var _writer: AVAssetWriter?
    let _lock = NSRecursiveLock()
    var _track: _MovieTrack?
    var _soundFormat: AudioStreamBasicDescription?
    var _alternateGroup: Int16 = 0
    var _enabledByGroup = true
    private var _finished = false
    private var _associations: [(AVAssetWriterInput, String)] = []
    private var _requests: [(DispatchQueue, @Sendable () -> Void)] = []
    private var _passRequests: [(DispatchQueue, @Sendable () -> Void)] = []
    private var _started = false
    // Encoding.
    private var _pcmFormat: AudioStreamBasicDescription?
    private var _pcmFormatDescription: CMFormatDescription?
    private var _resampler: _StreamResampler?
    private var _encoder: (any _PacketEncoder)?
    private var _encodedStart: CMTime?
    /// The frames given to the encoder, which the file presents (the packets hold priming and padding too).
    private var _encodedFrames: Int64 = 0
    private var _pendingPackets: [Data] = []

    open var expectsMediaDataInRealTime = false
    open var metadata: [AVMetadataItem] = []
    open var languageCode: String?
    open var extendedLanguageTag: String?
    open var naturalSize: CGSize = .zero
    open var transform: CGAffineTransform = .identity
    open var preferredVolume: Float = 1
    open var marksOutputTrackAsEnabled = true
    open var mediaTimeScale: CMTimeScale = 0
    /// Each append is a chunk of its own; these only shape how iOS interleaves.
    open var preferredMediaChunkDuration: CMTime = .invalid
    open var preferredMediaChunkAlignment = 0
    open var sampleReferenceBaseURL: URL?
    open var mediaDataLocation: MediaDataLocation = .interleavedWithMainMediaData
    open var performsMultiPassEncodingIfSupported = false
    /// AndroidKit's encoders make one pass.
    open var canPerformMultiplePasses: Bool { false }
    open var currentPassDescription: AVAssetWriterInputPassDescription? { nil }

    public init(mediaType: AVMediaType, outputSettings: [String: Any]?, sourceFormatHint: CMFormatDescription?) {
        if let settings = outputSettings, mediaType == .audio {
            let format = AVAudioFormat.number(settings[AVFormatIDKey]).map { AudioFormatID($0) } ?? kAudioFormatLinearPCM
            precondition(format == kAudioFormatLinearPCM || format == kAudioFormatMPEG4AAC,
                         "AVAssetWriterInput: AndroidKit encodes audio to linear PCM or AAC")
        }
        self.mediaType = mediaType
        self.outputSettings = outputSettings
        self.sourceFormatHint = sourceFormatHint
        super.init()
    }

    public convenience init(mediaType: AVMediaType, outputSettings: [String: Any]?) {
        self.init(mediaType: mediaType, outputSettings: outputSettings, sourceFormatHint: nil)
    }

    /// Whether the input takes another sample now: while the writer is writing and the input isn't finished.
    open var isReadyForMoreMediaData: Bool {
        _lock.withLock { !_finished && _writer?.status == .writing }
    }

    open func canAddTrackAssociation(withTrackOf input: AVAssetWriterInput, type trackAssociationType: String) -> Bool {
        _writer?.status == .unknown && input !== self && input._writer === _writer && trackAssociationType.utf8.count == 4
    }

    open func addTrackAssociation(withTrackOf input: AVAssetWriterInput, type trackAssociationType: String) {
        precondition(canAddTrackAssociation(withTrackOf: input, type: trackAssociationType),
                     "AVAssetWriterInput: the track association can't be added")
        _lock.withLock { _associations.append((input, trackAssociationType)) }
    }

    /// Calls the block on the queue whenever the input is ready, until it's marked as finished.
    open func requestMediaDataWhenReady(on queue: DispatchQueue, using block: @escaping @Sendable () -> Void) {
        let start = _lock.withLock { () -> Bool in
            _requests.append((queue, block))
            return _started
        }
        if start { _pump(queue, block) }
    }

    private func _pump(_ queue: DispatchQueue, _ block: @escaping @Sendable () -> Void) {
        queue.async { [weak self] in
            guard let self, self.isReadyForMoreMediaData else { return }
            block()
            self._pump(queue, block)
        }
    }

    /// Calls the block once: AndroidKit makes one pass, so there's no pass description after the first.
    open func respondToEachPassDescription(on queue: DispatchQueue, using block: @escaping @Sendable () -> Void) {
        let start = _lock.withLock { () -> Bool in
            _passRequests.append((queue, block))
            return _started
        }
        if start { queue.async(execute: block) }
    }

    open func markCurrentPassAsFinished() {}

    open func markAsFinished() {
        _lock.withLock { _finished = true }
    }

    // MARK: Appending

    open func append(_ sampleBuffer: CMSampleBuffer) -> Bool {
        guard let writer = _writer else { preconditionFailure("AVAssetWriterInput: append(_:) needs the input to be added to a writer") }
        precondition(writer.status != .unknown, "AVAssetWriterInput: append(_:) before startWriting()")
        guard writer.status == .writing else { return false }
        precondition(writer._sessionStart != nil, "AVAssetWriterInput: append(_:) before startSession(atSourceTime:)")
        precondition(!_lock.withLock { _finished }, "AVAssetWriterInput: append(_:) after markAsFinished()")
        do {
            try _lock.withLock {
                if try sampleBuffer.dataReadiness != .ready { try sampleBuffer.makeDataReady() }
                if mediaType == .audio, outputSettings != nil || writer._isSoundFile {
                    try _appendAudio(sampleBuffer, writer: writer)
                } else if mediaType == .video, outputSettings != nil {
                    throw _writerError("Encoding video from pixel buffers needs Core Video, which AndroidKit doesn't have yet; append encoded samples to an input without output settings",
                                       code: .encoderNotFound)
                } else {
                    try _appendStored(sampleBuffer, writer: writer)
                }
            }
            return true
        } catch {
            writer._fail(error)
            return false
        }
    }

    func _prepare(trackID: UInt32) throws {
        if _writer?._isSoundFile == true { return }
        var timescale = mediaTimeScale
        if timescale <= 0 {
            if mediaType == .audio {
                let settingsRate = outputSettings.flatMap { AVAudioFormat.number($0[AVSampleRateKey]) }
                let rate = settingsRate ?? sourceFormatHint?.audioStreamBasicDescription?.mSampleRate ?? 0
                timescale = rate > 0 ? Int32(rate) : 0
            } else {
                timescale = 600
            }
        }
        let track = _MovieTrack(id: trackID, mediaType: mediaType, timescale: timescale)
        _track = track
        if let settings = outputSettings, mediaType == .audio {
            let format = AVAudioFormat.number(settings[AVFormatIDKey]).map { AudioFormatID($0) } ?? kAudioFormatLinearPCM
            if format == kAudioFormatLinearPCM {
                let d = _PCMCodec.format(settings: settings, source: sourceFormatHint?.audioStreamBasicDescription)
                _pcmFormat = d
            } else {
                // AAC: the encoder takes 16-bit interleaved PCM.
                let rate = AVAudioFormat.number(settings[AVSampleRateKey]) ?? sourceFormatHint?.audioStreamBasicDescription?.mSampleRate ?? 44100
                let channels = AVAudioFormat.number(settings[AVNumberOfChannelsKey]).map { Int($0) }
                    ?? Int(sourceFormatHint?.audioStreamBasicDescription?.mChannelsPerFrame ?? 2)
                let bitRate = AVAudioFormat.number(settings[AVEncoderBitRateKey]).map { Int($0) } ?? (channels > 1 ? 128_000 : 64_000)
                guard let encoder = _MediaCodecs.aacEncoder(sampleRate: rate, channels: channels, bitRate: bitRate) else {
                    throw _writerError("Encoding AAC needs Android's MediaCodec", code: .encoderNotFound)
                }
                _encoder = encoder
                _pcmFormat = _PCMCodec.make(rate: rate, channels: UInt32(channels), bits: 16, float: false)
                track.timescale = Int32(rate)
            }
        }
    }

    func _writingStarted() {
        let (requests, passes): ([(DispatchQueue, @Sendable () -> Void)], [(DispatchQueue, @Sendable () -> Void)]) = _lock.withLock {
            _started = true
            if let track = _track {
                track.enabled = marksOutputTrackAsEnabled && _enabledByGroup
                track.language = languageCode
                track.extendedLanguageTag = extendedLanguageTag
                track.naturalSize = naturalSize
                track.transform = transform
                track.volume = preferredVolume
                track.alternateGroup = _alternateGroup
                track.metadata = metadata
                for (other, type) in _associations {
                    if let id = other._track?.id { track.references[type, default: []].append(id) }
                }
            }
            return (_requests, _passRequests)
        }
        for (queue, block) in requests { _pump(queue, block) }
        for (queue, block) in passes { queue.async(execute: block) }
    }

    /// The media time of a sample time, in the track's timescale.
    private func _ticks(_ t: CMTime, _ track: _MovieTrack) -> Int64 {
        CMTimeConvertScale(t, timescale: track.timescale, method: .roundHalfAwayFromZero).value
    }

    private func _appendStored(_ buffer: CMSampleBuffer, writer: AVAssetWriter) throws {
        guard let track = _track else { throw _writerError("The input isn't writing", code: .operationNotAllowed) }
        guard let format = buffer.formatDescription ?? sourceFormatHint else {
            throw _writerError("Samples appended without output settings need a format description", code: .incorrectlyConfigured)
        }
        let count = buffer.numSamples
        guard count > 0 else { return }
        let data = try buffer.dataBuffer?.dataBytes() ?? Data()
        if let asbd = format.audioStreamBasicDescription, asbd.mFormatID == kAudioFormatLinearPCM {
            // Linear PCM as it comes: frames, a chunk per buffer.
            if track.timescale <= 0 { track.timescale = Int32(asbd.mSampleRate) }
            track.isPCM = true
            let description = track.index(of: format)
            let offset = try writer._write(data)
            track.chunks.append(.init(offset: offset, sampleCount: count, description: description))
            if track.firstDecode == nil {
                let start = writer._sessionStart ?? .zero
                track.earliestPresentation = _ticks(buffer.presentationTimeStamp - start, track)
                track.firstDecode = 0
            }
            track.pcmFrames += Int64(count)
            return
        }
        if track.timescale <= 0 {
            track.timescale = format.audioStreamBasicDescription.map { Int32($0.mSampleRate) } ?? 600
        }
        let description = track.index(of: format)
        let timings = try buffer.sampleTimingInfos()
        let sizes = try buffer.sampleSizes()
        let packets = (try? buffer.audioStreamPacketDescriptions()) ?? []
        let offset = try writer._write(data)
        track.chunks.append(.init(offset: offset, sampleCount: count, description: description))
        let start = writer._sessionStart ?? .zero
        var pts = buffer.presentationTimeStamp
        for i in 0..<count {
            let timing = timings.count == 1 ? timings[0] : timings[i]
            let size = packets.count == count ? Int(packets[i].mDataByteSize) : sizes.count == 1 ? sizes[0] : (i < sizes.count ? sizes[i] : 0)
            var duration = timing.duration
            if timings.count == 1, count > 1 { if i > 0 { pts = pts + duration } } else { pts = timing.presentationTimeStamp }
            if !duration.isNumeric, let asbd = format.audioStreamBasicDescription, asbd.mFramesPerPacket > 0 {
                duration = CMTime(value: Int64(asbd.mFramesPerPacket), timescale: Int32(asbd.mSampleRate))
            }
            let dts = timings.count == 1 || !timing.decodeTimeStamp.isNumeric ? pts : timing.decodeTimeStamp
            let decode = _ticks(dts - start, track)
            let presentation = _ticks(pts - start, track)
            var sync = true, dependency: UInt8 = 0
            if mediaType == .video, i < buffer.sampleAttachments.count {
                let a = buffer.sampleAttachments[i]
                sync = !((a[.notSync] as? Bool) ?? false)
                if let d = a[.dependsOnOthers] as? Bool { dependency |= (d ? 1 : 2) << 4 }
                if let d = a[.isDependedOnByOthers] as? Bool { dependency |= (d ? 1 : 2) << 2 }
            }
            if let last = track.samples.last, last.duration == 0 || !timing.duration.isNumeric {
                track.samples[track.samples.count - 1].duration = max(0, decode - last.decodeTime)
            }
            track.samples.append(.init(size: size, decodeTime: decode, duration: duration.isNumeric ? _ticks(duration, track) : 0,
                                       compositionOffset: presentation - decode, isSync: sync, dependency: dependency, description: description))
            if track.firstDecode == nil { track.firstDecode = decode }
            track.earliestPresentation = min(track.earliestPresentation ?? presentation, presentation)
        }
    }

    /// Linear PCM in: converted to the settings' layout, or encoded.
    private func _appendAudio(_ buffer: CMSampleBuffer, writer: AVAssetWriter) throws {
        guard let source = buffer.formatDescription?.audioStreamBasicDescription, source.mFormatID == kAudioFormatLinearPCM, _PCMCodec.isSupported(source) else {
            throw _writerError("Audio inputs with output settings take linear PCM", code: .formatUnsupported)
        }
        let target = _soundFormat ?? _pcmFormat ?? source
        let frames = buffer.numSamples
        var samples = _PCMCodec.decode(try buffer.dataBuffer?.dataBytes() ?? Data(), source, frames: frames)
        samples = _PCMCodec.remap(samples, to: Int(target.mChannelsPerFrame))
        if _resampler == nil { _resampler = _StreamResampler(from: source.mSampleRate, to: target.mSampleRate) }
        samples = _resampler!.process(samples)
        let converted = _PCMCodec.encode(samples, target)
        let outFrames = samples.first?.count ?? 0
        if writer._isSoundFile {
            _ = try writer._write(converted)
            return
        }
        guard let track = _track else { return }
        if let encoder = _encoder {
            if _encodedStart == nil { _encodedStart = buffer.presentationTimeStamp }
            _encodedFrames += Int64(outFrames)
            let packets = try encoder.encode(interleavedInt16: converted, frames: outFrames)
            try _storeEncoded(packets, writer: writer, track: track)
            return
        }
        if _pcmFormatDescription == nil {
            _pcmFormatDescription = try CMFormatDescription(audioStreamBasicDescription: target, layoutSize: 0, layout: nil, magicCookie: nil)
        }
        let pcm = try CMSampleBuffer(dataBuffer: _blockBuffer(converted), formatDescription: _pcmFormatDescription!, numSamples: outFrames,
                                     presentationTimeStamp: buffer.presentationTimeStamp, packetDescriptions: [])
        if outFrames > 0 { try _appendStored(pcm, writer: writer) }
    }

    private func _storeEncoded(_ packets: [Data], writer: AVAssetWriter, track: _MovieTrack) throws {
        _pendingPackets += packets
        guard let encoder = _encoder, let format = encoder.formatDescription, !_pendingPackets.isEmpty else { return }
        let description = track.index(of: format)
        var data = Data()
        for p in _pendingPackets { data += p }
        let offset = try writer._write(data)
        track.chunks.append(.init(offset: offset, sampleCount: _pendingPackets.count, description: description))
        let start = writer._sessionStart ?? .zero
        let origin = _ticks((_encodedStart ?? start) - start, track)
        for p in _pendingPackets {
            let decode = origin + Int64(track.samples.count) * 1024
            track.samples.append(.init(size: p.count, decodeTime: decode, duration: 1024, compositionOffset: 0, isSync: true, dependency: 0,
                                       description: description))
            if track.firstDecode == nil { track.firstDecode = decode; track.earliestPresentation = decode }
        }
        _pendingPackets = []
    }

    /// Drains the encoder when the file is finished.
    func _flush() throws {
        guard let encoder = _encoder, let writer = _writer, let track = _track else { return }
        let packets = try encoder.finish()
        try _storeEncoded(packets, writer: writer, track: track)
        if encoder.formatDescription == nil, !_pendingPackets.isEmpty || track.samples.isEmpty && !packets.isEmpty {
            throw _writerError("The AAC encoder gave no configuration", code: .encodeFailed)
        }
        // The packets start with the encoder's priming and end with padding; the file says which frames play.
        let total = Int64(track.samples.count) * 1024
        let priming = min(Int64(encoder.primingFrames), total)
        track.priming = priming
        track.presentedFrames = max(0, min(_encodedFrames, total - priming))
    }
}

extension AVAssetWriterInput {
    /// Takes sample buffers for an input, as iOS 26's receiver API does.
    public class SampleBufferReceiver {
        let input: AVAssetWriterInput
        init(_ input: AVAssetWriterInput) { self.input = input }

        nonisolated(nonsending) public func append(_ sampleBuffer: CMReadySampleBuffer<CMSampleBuffer.DynamicContent>) async throws {
            while !input.isReadyForMoreMediaData, input._writer?.status == .writing { await Task.yield() }
            _ = try appendImmediately(sampleBuffer)
        }

        public func appendImmediately(_ sampleBuffer: CMReadySampleBuffer<CMSampleBuffer.DynamicContent>) throws -> Bool {
            guard input.isReadyForMoreMediaData else { return false }
            let ok = sampleBuffer.withUnsafeSampleBuffer { input.append($0) }
            if !ok, let error = input._writer?.error { throw error }
            return ok
        }

        public func finish() { input.markAsFinished() }
    }

    /// Takes timed metadata groups for a metadata input.
    public class MetadataReceiver {
        let adaptor: AVAssetWriterInputMetadataAdaptor
        init(_ adaptor: AVAssetWriterInputMetadataAdaptor) { self.adaptor = adaptor }

        nonisolated(nonsending) public func append(_ timedMetadataGroup: AVTimedMetadataGroup) async throws {
            while !adaptor.assetWriterInput.isReadyForMoreMediaData, adaptor.assetWriterInput._writer?.status == .writing { await Task.yield() }
            _ = try appendImmediately(timedMetadataGroup)
        }

        public func appendImmediately(_ timedMetadataGroup: AVTimedMetadataGroup) throws -> Bool {
            guard adaptor.assetWriterInput.isReadyForMoreMediaData else { return false }
            let ok = adaptor.append(timedMetadataGroup)
            if !ok, let error = adaptor.assetWriterInput._writer?.error { throw error }
            return ok
        }

        public func finish() { adaptor.assetWriterInput.markAsFinished() }
    }

    /// Takes captions for a text or subtitle input.
    public class CaptionReceiver {
        let adaptor: AVAssetWriterInputCaptionAdaptor
        init(_ adaptor: AVAssetWriterInputCaptionAdaptor) { self.adaptor = adaptor }

        nonisolated(nonsending) public func append(_ caption: AVCaption) async throws { _ = try appendImmediately(caption) }
        nonisolated(nonsending) public func append(_ captionGroup: AVCaptionGroup) async throws { _ = try appendImmediately(captionGroup) }

        public func appendImmediately(_ caption: AVCaption) throws -> Bool {
            let ok = adaptor.append(caption)
            if !ok, let error = adaptor.assetWriterInput._writer?.error { throw error }
            return ok
        }

        public func appendImmediately(_ captionGroup: AVCaptionGroup) throws -> Bool {
            let ok = adaptor.append(captionGroup)
            if !ok, let error = adaptor.assetWriterInput._writer?.error { throw error }
            return ok
        }

        public func finish() { adaptor.assetWriterInput.markAsFinished() }
    }

    /// Multi-pass encoding's passes: AndroidKit's encoders make one, so there are none to describe.
    public class MultiPassController {
        init() {}
        public var passDescriptions: (some AsyncSequence<AVAssetWriterInputPassDescription, Never>)? {
            nil as AsyncStream<AVAssetWriterInputPassDescription>?
        }
    }
}

/// Inputs that are alternatives to each other (languages of one audio track, say): the file's alternate group.
open class AVAssetWriterInputGroup: AVMediaSelectionGroup, @unchecked Sendable {
    public let inputs: [AVAssetWriterInput]
    public let defaultInput: AVAssetWriterInput?

    public init(inputs: [AVAssetWriterInput], defaultInput: AVAssetWriterInput?) {
        self.inputs = inputs
        self.defaultInput = defaultInput
        super.init(options: [], defaultOption: nil, allowsEmptySelection: defaultInput == nil, key: "AVAssetWriterInputGroup")
    }
}

/// Writes timed metadata groups as a metadata track's boxed samples.
open class AVAssetWriterInputMetadataAdaptor: NSObject, @unchecked Sendable {
    public let assetWriterInput: AVAssetWriterInput

    public init(assetWriterInput input: AVAssetWriterInput) {
        precondition(input.mediaType == .metadata && input.outputSettings == nil,
                     "AVAssetWriterInputMetadataAdaptor: the input must be a metadata input without output settings")
        assetWriterInput = input
        super.init()
    }

    open func append(_ timedMetadataGroup: AVTimedMetadataGroup) -> Bool {
        let hint = assetWriterInput.sourceFormatHint
        guard let buffer = try? _MetadataSamples.sampleBuffer(timedMetadataGroup, formatHint: hint) else {
            assetWriterInput._writer?._fail(_writerError("The metadata group's items couldn't be written", code: .invalidSourceMedia))
            return false
        }
        return assetWriterInput.append(buffer)
    }
}

/// Writes captions as 3GPP timed text samples.
open class AVAssetWriterInputCaptionAdaptor: NSObject, @unchecked Sendable {
    public let assetWriterInput: AVAssetWriterInput
    private var format: CMFormatDescription?

    public init(assetWriterInput input: AVAssetWriterInput) {
        assetWriterInput = input
        super.init()
    }

    open func append(_ caption: AVCaption) -> Bool {
        append(AVCaptionGroup(captions: [caption], timeRange: caption.timeRange))
    }

    open func append(_ captionGroup: AVCaptionGroup) -> Bool {
        do {
            if format == nil {
                format = try assetWriterInput.sourceFormatHint
                    ?? CMFormatDescription(mediaType: assetWriterInput.mediaType == .subtitle ? .subtitle : .text,
                                           mediaSubType: CMFormatDescription.MediaSubType(string: "tx3g"))
            }
            let text = captionGroup.captions.map(\.text).joined(separator: "\n")
            var sample = Data([UInt8(text.utf8.count >> 8 & 0xFF), UInt8(text.utf8.count & 0xFF)])
            sample += Data(text.utf8)
            let range = captionGroup.timeRange
            let buffer = try CMSampleBuffer(dataBuffer: _blockBuffer(sample), formatDescription: format, numSamples: 1,
                                            sampleTimings: [CMSampleTimingInfo(duration: range.duration, presentationTimeStamp: range.start, decodeTimeStamp: .invalid)],
                                            sampleSizes: [sample.count])
            return assetWriterInput.append(buffer)
        } catch {
            assetWriterInput._writer?._fail(error)
            return false
        }
    }
}

// MARK: - Boxed metadata samples

enum _MetadataSamples {
    /// A group's items as one boxed metadata sample: a box per item, whose type is the key's local ID.
    static func sampleBuffer(_ group: AVTimedMetadataGroup, formatHint: CMFormatDescription?) throws -> CMSampleBuffer {
        let format = try formatHint ?? formatDescription(for: group.items)
        let ids = format.identifiers
        var sample = Data()
        for item in group.items {
            guard let identifier = item.identifier?.rawValue, let index = ids.firstIndex(of: identifier) else { continue }
            let value = encode(item)
            var b = _BoxWriter()
            b.u32(UInt32(8 + value.count)); b.u32(UInt32(index + 1)); b.raw(value)
            sample += b.data
        }
        let range = group.timeRange
        return try CMSampleBuffer(dataBuffer: _blockBuffer(sample), formatDescription: format, numSamples: 1,
                                  sampleTimings: [CMSampleTimingInfo(duration: range.duration, presentationTimeStamp: range.start, decodeTimeStamp: .invalid)],
                                  sampleSizes: [sample.count])
    }

    static func dataType(_ item: AVMetadataItem) -> String {
        if let type = item.dataType { return type }
        if item.stringValue != nil { return kCMMetadataBaseDataType_UTF8 as String }
        if let n = item.numberValue {
            let code = String(cString: n.objCType)
            return code == "d" || code == "f" ? kCMMetadataBaseDataType_Float64 as String : kCMMetadataBaseDataType_SInt64 as String
        }
        return kCMMetadataBaseDataType_RawData as String
    }

    static func formatDescription(for items: [AVMetadataItem]) throws -> CMFormatDescription {
        var specs: [[String: Any]] = []
        var seen = Set<String>()
        for item in items {
            guard let id = item.identifier?.rawValue, seen.insert(id).inserted else { continue }
            specs.append([kCMMetadataFormatDescriptionMetadataSpecificationKey_Identifier as String: id,
                          kCMMetadataFormatDescriptionMetadataSpecificationKey_DataType as String: dataType(item)])
        }
        var out: CMFormatDescription?
        let status = CMMetadataFormatDescriptionCreateWithMetadataSpecifications(allocator: nil, metadataType: kCMMetadataFormatType_Boxed,
                                                                                 metadataSpecifications: specs as CFArray, formatDescriptionOut: &out)
        guard status == 0, let out else { throw _writerError("The metadata items have no identifiers", code: .invalidSourceMedia) }
        return out
    }

    static func encode(_ item: AVMetadataItem) -> Data {
        let type = dataType(item)
        if let s = item.stringValue {
            if type == kCMMetadataBaseDataType_UTF16 as String { return s.data(using: .utf16BigEndian) ?? Data() }
            return Data(s.utf8)
        }
        if let n = item.numberValue {
            switch type {
            case kCMMetadataBaseDataType_SInt8 as String: return Data([UInt8(bitPattern: n.int8Value)])
            case kCMMetadataBaseDataType_UInt8 as String: return Data([n.uint8Value])
            case kCMMetadataBaseDataType_SInt16 as String: return withUnsafeBytes(of: n.int16Value.bigEndian) { Data($0) }
            case kCMMetadataBaseDataType_UInt16 as String: return withUnsafeBytes(of: n.uint16Value.bigEndian) { Data($0) }
            case kCMMetadataBaseDataType_SInt32 as String: return withUnsafeBytes(of: n.int32Value.bigEndian) { Data($0) }
            case kCMMetadataBaseDataType_UInt32 as String: return withUnsafeBytes(of: n.uint32Value.bigEndian) { Data($0) }
            case kCMMetadataBaseDataType_UInt64 as String: return withUnsafeBytes(of: n.uint64Value.bigEndian) { Data($0) }
            case kCMMetadataBaseDataType_Float32 as String: return withUnsafeBytes(of: n.floatValue.bitPattern.bigEndian) { Data($0) }
            case kCMMetadataBaseDataType_Float64 as String: return withUnsafeBytes(of: n.doubleValue.bitPattern.bigEndian) { Data($0) }
            default: return withUnsafeBytes(of: n.int64Value.bigEndian) { Data($0) }
            }
        }
        return item.dataValue ?? Data()
    }

    static func decode(_ payload: Data, dataType type: String) -> (any NSCopying & NSObjectProtocol)? {
        func be<T: FixedWidthInteger>(_: T.Type) -> T? {
            guard payload.count == MemoryLayout<T>.size else { return nil }
            return payload.reduce(T(0)) { $0 << 8 | T(truncatingIfNeeded: $1) }
        }
        switch type {
        case kCMMetadataBaseDataType_UTF8 as String: return String(decoding: payload, as: UTF8.self) as NSString
        case kCMMetadataBaseDataType_UTF16 as String: return (String(data: payload, encoding: .utf16BigEndian) ?? "") as NSString
        case kCMMetadataBaseDataType_SInt8 as String: return be(Int8.self).map { NSNumber(value: $0) }
        case kCMMetadataBaseDataType_UInt8 as String: return be(UInt8.self).map { NSNumber(value: $0) }
        case kCMMetadataBaseDataType_SInt16 as String: return be(Int16.self).map { NSNumber(value: $0) }
        case kCMMetadataBaseDataType_UInt16 as String: return be(UInt16.self).map { NSNumber(value: $0) }
        case kCMMetadataBaseDataType_SInt32 as String: return be(Int32.self).map { NSNumber(value: $0) }
        case kCMMetadataBaseDataType_UInt32 as String: return be(UInt32.self).map { NSNumber(value: $0) }
        case kCMMetadataBaseDataType_SInt64 as String: return be(Int64.self).map { NSNumber(value: $0) }
        case kCMMetadataBaseDataType_UInt64 as String: return be(UInt64.self).map { NSNumber(value: $0) }
        case kCMMetadataBaseDataType_Float32 as String: return be(UInt32.self).map { NSNumber(value: Float(bitPattern: $0)) }
        case kCMMetadataBaseDataType_Float64 as String: return be(UInt64.self).map { NSNumber(value: Double(bitPattern: $0)) }
        default:
            if type.hasPrefix("com.apple.quicktime.") || type.hasSuffix("ISO6709") { return String(decoding: payload, as: UTF8.self) as NSString }
            return payload as NSData
        }
    }

    /// QuickTime's well-known data type codes, for key entries that store one.
    private static let wellKnown: [UInt32: CFString] = [
        0: kCMMetadataBaseDataType_RawData, 1: kCMMetadataBaseDataType_UTF8, 2: kCMMetadataBaseDataType_UTF16,
        12: kCMMetadataBaseDataType_GIF, 13: kCMMetadataBaseDataType_JPEG, 14: kCMMetadataBaseDataType_PNG,
        23: kCMMetadataBaseDataType_Float32, 24: kCMMetadataBaseDataType_Float64, 27: kCMMetadataBaseDataType_BMP,
        65: kCMMetadataBaseDataType_SInt8, 66: kCMMetadataBaseDataType_SInt16, 67: kCMMetadataBaseDataType_SInt32,
        74: kCMMetadataBaseDataType_SInt64, 75: kCMMetadataBaseDataType_UInt8, 76: kCMMetadataBaseDataType_UInt16,
        77: kCMMetadataBaseDataType_UInt32, 78: kCMMetadataBaseDataType_UInt64,
    ]

    /// A key entry's data type: a well-known code (namespace 0) or a reverse-DNS name (namespace 1).
    static func dataType(_ value: Any?, namespace: Any?) -> String {
        if let string = value as? String { return string }
        guard let data = value as? Data else { return kCMMetadataBaseDataType_RawData as String }
        let space = (namespace as? NSNumber)?.intValue ?? (data.count == 4 ? 0 : 1)
        if space == 0, data.count == 4 {
            let code = data.reduce(UInt32(0)) { $0 << 8 | UInt32($1) }
            return (wellKnown[code] ?? kCMMetadataBaseDataType_RawData) as String
        }
        return String(decoding: data, as: UTF8.self)
    }

    /// The items of a boxed metadata sample.
    static func items(_ buffer: CMSampleBuffer) -> [AVMetadataItem]? {
        guard let format = buffer.formatDescription, format.mediaType == .metadata, let data = try? buffer.dataBuffer?.dataBytes() else { return nil }
        let ids = format.identifiers
        var reader = _Bytes(data)
        var items: [AVMetadataItem] = []
        let time = buffer.presentationTimeStamp, duration = buffer.duration
        while let box = reader.nextBox() {
            let local = box.typeCode
            guard local >= 1, Int(local) <= ids.count, let key = format.keyWithLocalID(local) else { continue }
            let type = dataType(key[kCMMetadataFormatDescriptionKey_DataType as String],
                                namespace: key[kCMMetadataFormatDescriptionKey_DataTypeNamespace as String])
            let item = AVMutableMetadataItem()
            item.identifier = AVMetadataIdentifier(rawValue: ids[Int(local) - 1])
            item.dataType = type
            item.value = decode(box.payload, dataType: type)
            item.time = time
            item.duration = duration
            items.append(item)
        }
        return items
    }
}

extension AVTimedMetadataGroup {
    /// The group in a boxed metadata sample buffer; nil when it isn't one.
    public convenience init?(sampleBuffer: CMSampleBuffer) {
        guard let items = _MetadataSamples.items(sampleBuffer) else { return nil }
        self.init(items: items, timeRange: CMTimeRange(start: sampleBuffer.presentationTimeStamp, duration: sampleBuffer.duration))
    }

    public convenience init?(sampleBuffer: CMReadySampleBuffer<CMSampleBuffer.DynamicContent>) {
        let buffer = sampleBuffer.withUnsafeSampleBuffer { $0 }
        self.init(sampleBuffer: buffer)
    }

    /// A boxed metadata description of the group's items' identifiers and data types.
    public func copyFormatDescription() -> CMMetadataFormatDescription? {
        try? _MetadataSamples.formatDescription(for: items)
    }
}
