import Foundation
import CoreMedia

// AVAssetReader: an asset's samples as CMSampleBuffers. Samples come from the file's own sample tables (MP4 and
// QuickTime files, and the sound data of WAVE, AIFF and CAF files), so passthrough reading and linear PCM work the
// same on Android and on hosts. Encoded audio is decoded on Android with MediaExtractor and MediaCodec; tracks of
// files AndroidKit can't read itself come from MediaExtractor.

/// Reads the samples of an asset's tracks.
open class AVAssetReader: NSObject, @unchecked Sendable {
    public enum Status: Int, Sendable, Equatable, Hashable {
        case unknown = 0
        case reading = 1
        case completed = 2
        case failed = 3
        case cancelled = 4
    }

    let lock = NSRecursiveLock()
    private var _status: Status = .unknown
    private var _error: (any Error)?
    private var _outputs: [AVAssetReaderOutput] = []
    private var _timeRange = CMTimeRange(start: .zero, duration: .positiveInfinity)
    public let asset: AVAsset

    public init(asset: AVAsset) throws {
        self.asset = asset
        super.init()
    }

    open var status: Status { lock.withLock { _status } }
    open var error: (any Error)? { lock.withLock { _error } }
    open var outputs: [AVAssetReaderOutput] { lock.withLock { _outputs } }

    /// The range to read; set it before reading starts.
    open var timeRange: CMTimeRange {
        get { lock.withLock { _timeRange } }
        set {
            lock.withLock {
                precondition(_status == .unknown, "AVAssetReader: timeRange can't change once reading has started")
                _timeRange = newValue
            }
        }
    }

    open func canAdd(_ output: AVAssetReaderOutput) -> Bool {
        lock.withLock { _status == .unknown && output._reader == nil && output._canRead(from: asset) }
    }

    open func add(_ output: AVAssetReaderOutput) {
        lock.withLock {
            precondition(_status == .unknown, "AVAssetReader: outputs can't be added once reading has started")
            precondition(output._reader == nil, "AVAssetReader: the output belongs to a reader already")
            output._reader = self
            _outputs.append(output)
        }
    }

    /// Prepares the outputs; false (with `error` set) when one can't read its track.
    @discardableResult
    open func startReading() -> Bool {
        do {
            try start()
            return true
        } catch {
            return false
        }
    }

    public func start() throws {
        let (outputs, range): ([AVAssetReaderOutput], CMTimeRange) = try lock.withLock {
            guard _status == .unknown else {
                throw AVError(.operationNotAllowed, userInfo: [NSLocalizedDescriptionKey: "The reader has already started"])
            }
            return (_outputs, _timeRange)
        }
        do {
            // A loaded asset reads quickly; this loads it if it hasn't been.
            _ = asset._infoNow()
            for output in outputs { try output._prepare(range: range) }
            lock.withLock { _status = .reading }
        } catch {
            _fail(error)
            throw error
        }
    }

    /// Stops reading; outputs return nil from then on.
    open func cancelReading() {
        lock.withLock {
            if _status == .reading || _status == .unknown { _status = .cancelled }
        }
        for output in outputs { output._stop() }
    }

    func _fail(_ error: any Error) {
        lock.withLock {
            guard _status != .cancelled else { return }
            _status = .failed
            _error = error
        }
    }

    /// Called when an output has handed out its last sample.
    func _outputFinished() {
        lock.withLock {
            guard _status == .reading, _outputs.allSatisfy(\._isFinished) else { return }
            _status = .completed
        }
    }

    // MARK: Providers

    public func outputProvider(for output: AVAssetReaderOutput) -> sending AVAssetReaderOutput.Provider<CMReadySampleBuffer<CMSampleBuffer.DynamicContent>> {
        _addForProvider(output)
        return AVAssetReaderOutput.Provider(output) { CMReadySampleBuffer(unsafeBuffer: $0) }
    }

    public func outputProviderWithRandomAccess(for output: AVAssetReaderOutput) -> sending (AVAssetReaderOutput.Provider<CMReadySampleBuffer<CMSampleBuffer.DynamicContent>>, AVAssetReaderOutput.RandomAccessController) {
        output.supportsRandomAccess = true
        return (outputProvider(for: output), AVAssetReaderOutput.RandomAccessController(output))
    }

    public func outputMetadataProvider(for output: AVAssetReaderTrackOutput) -> sending AVAssetReaderOutput.Provider<AVTimedMetadataGroup> {
        _addForProvider(output)
        return AVAssetReaderOutput.Provider(output) { AVTimedMetadataGroup(sampleBuffer: $0) }
    }

    public func outputMetadataProviderWithRandomAccess(for output: AVAssetReaderTrackOutput) -> sending (AVAssetReaderOutput.Provider<AVTimedMetadataGroup>, AVAssetReaderOutput.RandomAccessController) {
        output.supportsRandomAccess = true
        return (outputMetadataProvider(for: output), AVAssetReaderOutput.RandomAccessController(output))
    }

    public func outputCaptionProvider(for output: AVAssetReaderTrackOutput, validationDelegate: (any AVAssetReaderCaptionValidationHandling)? = nil) -> sending AVAssetReaderOutput.Provider<AVCaptionGroup> {
        _addForProvider(output)
        let adaptor = AVAssetReaderOutputCaptionAdaptor(_output: output)
        adaptor.validationDelegate = validationDelegate
        let provider = AVAssetReaderOutput.Provider<AVCaptionGroup>(output) { adaptor._group(from: $0) }
        provider._captions = adaptor
        return provider
    }

    public func outputCaptionProviderWithRandomAccess(for output: AVAssetReaderTrackOutput, validationDelegate: (any AVAssetReaderCaptionValidationHandling)? = nil) -> sending (AVAssetReaderOutput.Provider<AVCaptionGroup>, AVAssetReaderOutput.RandomAccessController) {
        output.supportsRandomAccess = true
        return (outputCaptionProvider(for: output, validationDelegate: validationDelegate), AVAssetReaderOutput.RandomAccessController(output))
    }

    private func _addForProvider(_ output: AVAssetReaderOutput) {
        if output._reader == nil { add(output) }
    }
}

// MARK: - Outputs

/// Hands out the samples of a reader's track, one CMSampleBuffer at a time.
open class AVAssetReaderOutput: NSObject, @unchecked Sendable {
    weak var _reader: AVAssetReader?
    let _lock = NSRecursiveLock()
    var _producer: (any _SampleProducer)?
    var _pendingRanges: [CMTimeRange] = []
    var _configurationFinal = false
    var _isFinished = false
    var _stopped = false
    private var _alwaysCopies = true
    private var _randomAccess = false

    override init() { super.init() }

    open var mediaType: AVMediaType { .video }

    /// Whether samples are copies the app may change; AndroidKit's always are.
    open var alwaysCopiesSampleData: Bool {
        get { _lock.withLock { _alwaysCopies } }
        set { _lock.withLock { _alwaysCopies = newValue } }
    }

    /// Whether `reset(forReadingTimeRanges:)` may be called; set before reading starts.
    open var supportsRandomAccess: Bool {
        get { _lock.withLock { _randomAccess } }
        set {
            _lock.withLock {
                precondition(_reader == nil || _reader?.status == .unknown, "AVAssetReaderOutput: supportsRandomAccess can't change once reading has started")
                _randomAccess = newValue
            }
        }
    }

    /// The next sample buffer, or nil when the range has been read (or reading failed or was cancelled).
    open func copyNextSampleBuffer() -> CMSampleBuffer? {
        guard let reader = _reader else {
            preconditionFailure("AVAssetReaderOutput: copyNextSampleBuffer() needs the output to be added to a reader")
        }
        precondition(reader.status != .unknown, "AVAssetReaderOutput: copyNextSampleBuffer() before startReading()")
        guard reader.status == .reading else { return nil }
        return _lock.withLock { () -> CMSampleBuffer? in
            guard !_stopped, !_isFinished else { return nil }
            while true {
                do {
                    if let buffer = try _producer?.next() { return buffer }
                } catch {
                    reader._fail(error)
                    return nil
                }
                // The range is done: with random access, wait for more ranges until the configuration is final.
                if !_pendingRanges.isEmpty {
                    let range = _pendingRanges.removeFirst()
                    do { _producer = try _makeProducer(range: range) } catch { reader._fail(error); return nil }
                    continue
                }
                _producer = nil
                if !supportsRandomAccess || _configurationFinal {
                    _isFinished = true
                    reader._outputFinished()
                }
                return nil
            }
        }
    }

    /// Reads these ranges next, in order (after the current one ends); needs `supportsRandomAccess`.
    open func reset(forReadingTimeRanges timeRanges: [NSValue]) {
        _reset(timeRanges.map(\.timeRangeValue))
    }

    func _reset(_ ranges: [CMTimeRange]) {
        _lock.withLock {
            precondition(supportsRandomAccess, "AVAssetReaderOutput: reset(forReadingTimeRanges:) needs supportsRandomAccess")
            precondition(!_configurationFinal, "AVAssetReaderOutput: reset(forReadingTimeRanges:) after markConfigurationAsFinal()")
            precondition(_reader?.status == .reading, "AVAssetReaderOutput: reset(forReadingTimeRanges:) while the reader isn't reading")
            var last = CMTime.negativeInfinity
            for range in ranges {
                precondition(range.isValid && range.start >= last, "AVAssetReaderOutput: the time ranges must be valid, in order and not overlap")
                last = range.end
            }
            _producer = nil
            _pendingRanges = ranges
        }
    }

    /// No more resets: the output finishes after the ranges it has.
    open func markConfigurationAsFinal() {
        _lock.withLock { _configurationFinal = true }
        if _lock.withLock({ _producer == nil && _pendingRanges.isEmpty && supportsRandomAccess }) {
            _lock.withLock { _isFinished = true }
            _reader?._outputFinished()
        }
    }

    // What subclasses provide.
    func _canRead(from asset: AVAsset) -> Bool { true }
    func _makeProducer(range: CMTimeRange) throws -> any _SampleProducer { throw _readerError("The output can't read its media") }

    func _prepare(range: CMTimeRange) throws {
        let producer = try _makeProducer(range: range)
        _lock.withLock { _producer = producer }
    }

    func _stop() { _lock.withLock { _stopped = true; _producer = nil } }
}

func _readerError(_ reason: String, code: AVError.Code = .operationNotSupportedForAsset) -> NSError {
    AVError(code, userInfo: [NSLocalizedDescriptionKey: "The operation couldn't be completed", NSLocalizedFailureReasonErrorKey: reason]) as NSError
}

extension AVAssetReaderOutput {
    /// What a provider hands out: sample buffers, timed metadata groups or caption groups.
    public protocol SupportedPayload {}

    /// Hands out an output's samples as values, asynchronously.
    public class Provider<Payload> where Payload: AVAssetReaderOutput.SupportedPayload {
        let output: AVAssetReaderOutput
        let transform: (CMSampleBuffer) -> Payload?
        var _captions: AVAssetReaderOutputCaptionAdaptor?

        init(_ output: AVAssetReaderOutput, transform: @escaping (CMSampleBuffer) -> Payload?) {
            self.output = output
            self.transform = transform
        }

        /// The next value, or nil at the end of the range. Throws when reading failed.
        nonisolated(nonsending) public func next() async throws -> Payload? {
            while true {
                guard let buffer = output.copyNextSampleBuffer() else {
                    if let error = output._reader?.error { throw error }
                    return nil
                }
                if let value = transform(buffer) { return value }
            }
        }
    }

    /// Picks the ranges a random-access provider reads next.
    public class RandomAccessController {
        let output: AVAssetReaderOutput
        init(_ output: AVAssetReaderOutput) { self.output = output }
        public func markConfigurationAsFinal() { output.markConfigurationAsFinal() }
        public func resetForReading(timeRanges: [CMTimeRange]) { output._reset(timeRanges) }
    }
}

extension AVAssetReaderOutput.Provider where Payload == AVCaptionGroup {
    /// The group's captions that weren't in the groups handed out before.
    public func captionsNotPresentInPreviousGroups(in captionGroup: AVCaptionGroup) -> [AVCaption] {
        _captions?.captionsNotPresentInPreviousGroups(in: captionGroup) ?? captionGroup.captions
    }
}

extension CMReadySampleBuffer: AVAssetReaderOutput.SupportedPayload where Content == CMSampleBuffer.DynamicContent {}
extension AVTimedMetadataGroup: AVAssetReaderOutput.SupportedPayload {}
extension AVCaptionGroup: AVAssetReaderOutput.SupportedPayload {}

/// Reads one track: its samples as stored (`outputSettings` nil), or audio decoded to linear PCM.
open class AVAssetReaderTrackOutput: AVAssetReaderOutput, @unchecked Sendable {
    public let track: AVAssetTrack
    public let outputSettings: [String: Any]?
    open var audioTimePitchAlgorithm: AVAudioTimePitchAlgorithm = .spectral

    public init(track: AVAssetTrack, outputSettings: [String: Any]?) {
        if let settings = outputSettings, track.mediaType == .audio {
            let format = AVAudioFormat.number(settings[AVFormatIDKey]).map { AudioFormatID($0) } ?? kAudioFormatLinearPCM
            precondition(format == kAudioFormatLinearPCM, "AVAssetReaderTrackOutput: audio output settings must ask for linear PCM")
        }
        self.track = track
        self.outputSettings = outputSettings
        super.init()
    }

    open override var mediaType: AVMediaType { track.mediaType }

    override func _canRead(from asset: AVAsset) -> Bool { track.asset === asset }

    override func _makeProducer(range: CMTimeRange) throws -> any _SampleProducer {
        let spans = try _ReaderSource.spans(for: track)
        guard let settings = outputSettings else { return try _ReaderSource.passthrough(track: track, spans: spans, range: range) }
        switch track.mediaType {
        case .audio:
            return try _DecodedAudioProducer(track: track, spans: spans, range: range, settings: settings)
        case .video:
            throw _readerError("Decoding video to pixel buffers needs Core Video, which AndroidKit doesn't have yet; read the samples as stored (outputSettings nil)",
                               code: .decoderNotFound)
        default:
            return try _ReaderSource.passthrough(track: track, spans: spans, range: range)
        }
    }
}

/// Reads audio tracks mixed together as linear PCM, with an audio mix's volumes.
open class AVAssetReaderAudioMixOutput: AVAssetReaderOutput, @unchecked Sendable {
    public let audioTracks: [AVAssetTrack]
    public let audioSettings: [String: Any]?
    open var audioMix: AVAudioMix?
    open var audioTimePitchAlgorithm: AVAudioTimePitchAlgorithm = .spectral

    public init(audioTracks: [AVAssetTrack], audioSettings: [String: Any]?) {
        precondition(!audioTracks.isEmpty && audioTracks.allSatisfy { $0.mediaType == .audio },
                     "AVAssetReaderAudioMixOutput: the tracks must be audio tracks")
        if let settings = audioSettings {
            let format = AVAudioFormat.number(settings[AVFormatIDKey]).map { AudioFormatID($0) } ?? kAudioFormatLinearPCM
            precondition(format == kAudioFormatLinearPCM, "AVAssetReaderAudioMixOutput: audio settings must ask for linear PCM")
        }
        self.audioTracks = audioTracks
        self.audioSettings = audioSettings
        super.init()
    }

    open override var mediaType: AVMediaType { .audio }

    override func _canRead(from asset: AVAsset) -> Bool { audioTracks.allSatisfy { $0.asset === asset } }

    override func _makeProducer(range: CMTimeRange) throws -> any _SampleProducer {
        try _MixProducer(tracks: audioTracks, range: range, settings: audioSettings ?? [:], mix: audioMix)
    }
}

/// Reads video tracks composed by a video composition, as pixel buffers.
open class AVAssetReaderVideoCompositionOutput: AVAssetReaderOutput, @unchecked Sendable {
    public let videoTracks: [AVAssetTrack]
    public let videoSettings: [String: Any]?
    open var videoComposition: AVVideoComposition?

    public init(videoTracks: [AVAssetTrack], videoSettings: [String: Any]?) {
        self.videoTracks = videoTracks
        self.videoSettings = videoSettings
        super.init()
    }

    open override var mediaType: AVMediaType { .video }
    /// The compositor the composition names, once reading has started (reading composed video needs Core Video, so
    /// there's none yet).
    open var customVideoCompositor: (any AVVideoCompositing)? { nil }

    override func _canRead(from asset: AVAsset) -> Bool { videoTracks.allSatisfy { $0.asset === asset } }

    override func _makeProducer(range: CMTimeRange) throws -> any _SampleProducer {
        throw _readerError("Composed video frames are pixel buffers, which need Core Video; AndroidKit doesn't have it yet", code: .decoderNotFound)
    }
}

/// Reads where a track's samples are in their file, without their data.
open class AVAssetReaderSampleReferenceOutput: AVAssetReaderOutput, @unchecked Sendable {
    public let track: AVAssetTrack

    public init(track: AVAssetTrack) {
        self.track = track
        super.init()
    }

    open override var mediaType: AVMediaType { track.mediaType }

    override func _canRead(from asset: AVAsset) -> Bool { track.asset === asset }

    override func _makeProducer(range: CMTimeRange) throws -> any _SampleProducer {
        let spans = try _ReaderSource.spans(for: track)
        guard !spans.isEmpty else { throw _readerError("AndroidKit reads sample references from MP4 and QuickTime files only") }
        return _TableProducer(spans: spans, range: range, references: true)
    }
}

/// Timed metadata groups from a metadata track's samples.
open class AVAssetReaderOutputMetadataAdaptor: NSObject, @unchecked Sendable {
    public let assetReaderTrackOutput: AVAssetReaderTrackOutput

    public init(assetReaderTrackOutput trackOutput: AVAssetReaderTrackOutput) {
        precondition(trackOutput.outputSettings == nil, "AVAssetReaderOutputMetadataAdaptor: the track output must read samples as stored")
        assetReaderTrackOutput = trackOutput
        super.init()
    }

    /// The next group, or nil at the end.
    open func nextTimedMetadataGroup() -> AVTimedMetadataGroup? {
        while let buffer = assetReaderTrackOutput.copyNextSampleBuffer() {
            if let group = AVTimedMetadataGroup(sampleBuffer: buffer) { return group }
        }
        return nil
    }
}

/// Caption groups from a text or subtitle track's samples (3GPP timed text).
open class AVAssetReaderOutputCaptionAdaptor: NSObject, @unchecked Sendable {
    public let assetReaderTrackOutput: AVAssetReaderTrackOutput
    open weak var validationDelegate: (any AVAssetReaderCaptionValidationHandling)?
    private var _seen: [AVCaption] = []

    public init(assetReaderTrackOutput trackOutput: AVAssetReaderTrackOutput) {
        assetReaderTrackOutput = trackOutput
        super.init()
    }

    init(_output trackOutput: AVAssetReaderTrackOutput) {
        assetReaderTrackOutput = trackOutput
        super.init()
    }

    open func nextCaptionGroup() -> AVCaptionGroup? {
        while let buffer = assetReaderTrackOutput.copyNextSampleBuffer() {
            if let group = _group(from: buffer) { return group }
        }
        return nil
    }

    /// The captions of the group that the groups read before didn't have.
    open func captionsNotPresentInPreviousGroups(in captionGroup: AVCaptionGroup) -> [AVCaption] {
        captionGroup.captions.filter { caption in !_seen.contains { $0.text == caption.text && $0.timeRange == caption.timeRange } }
    }

    func _group(from buffer: CMSampleBuffer) -> AVCaptionGroup? {
        let range = CMTimeRange(start: buffer.presentationTimeStamp, duration: buffer.duration)
        guard let data = try? buffer.dataBuffer?.dataBytes(), data.count >= 2 else { return AVCaptionGroup(timeRange: range) }
        // A 3GPP text sample: a 16-bit length and the UTF-8 (or UTF-16 with a byte order mark) text.
        let length = Int(data[data.startIndex]) << 8 | Int(data[data.startIndex + 1])
        let body = data.dropFirst(2).prefix(length)
        let text: String
        if body.starts(with: [0xFE, 0xFF]) {
            text = String(data: Data(body.dropFirst(2)), encoding: .utf16BigEndian) ?? ""
        } else {
            text = String(decoding: body, as: UTF8.self)
        }
        guard !text.isEmpty else { return AVCaptionGroup(timeRange: range) }
        let caption = AVCaption(text, timeRange: range)
        let group = AVCaptionGroup(captions: [caption], timeRange: range)
        _seen = group.captions
        return group
    }
}

// MARK: - Producers

/// Makes the sample buffers an output hands out.
protocol _SampleProducer: AnyObject {
    func next() throws -> CMSampleBuffer?
}

/// A stretch of a file's track that plays over a range of the reader's track.
struct _TrackSpan {
    var table: _SampleTable
    var source: CMTimeRange
    var target: CMTimeRange

    /// The track time of a media time.
    func targetTime(_ t: CMTime) -> CMTime {
        guard source.duration.isNumeric, target.duration.isNumeric, source.duration != target.duration, source.duration > .zero else {
            return t - source.start + target.start
        }
        return CMTimeMapTimeFromRangeToRange(t, fromRange: source, toRange: target)
    }

    func sourceTime(_ t: CMTime) -> CMTime {
        guard source.duration.isNumeric, target.duration.isNumeric, source.duration != target.duration, target.duration > .zero else {
            return t - target.start + source.start
        }
        return CMTimeMapTimeFromRangeToRange(t, fromRange: target, toRange: source)
    }

    var scale: Double {
        guard source.duration.isNumeric, target.duration.isNumeric, source.duration > .zero else { return 1 }
        return target.duration.seconds / source.duration.seconds
    }
}

enum _ReaderSource {
    /// Where a track's samples are: its file's table, or each edit's file for compositions and edited movies.
    static func spans(for track: AVAssetTrack) throws -> [_TrackSpan] {
        let everything = CMTimeRange(start: .zero, duration: .positiveInfinity)
        if let edited = track as? _EditedTrack {
            var spans: [_TrackSpan] = []
            for edit in edited._editList.edits {
                guard let source = edit.source, let url = edit.url else { continue }
                guard let table = _SampleTables.table(for: url, trackID: edit.trackID) else {
                    throw _readerError("AndroidKit reads edited tracks from MP4, QuickTime and sound files on the device only")
                }
                spans.append(_TrackSpan(table: table, source: source, target: edit.target))
            }
            return spans
        }
        if let table = track._sampleTable() {
            // Encoded audio plays only its time range: the priming before and the padding after are trimmed.
            let range = track._info.timeRange
            if table.mediaType == .audio, !table.isPCM, table.mediaTimeShift > 0, range.duration.isNumeric, range.duration > .zero {
                return [_TrackSpan(table: table, source: range, target: range)]
            }
            return [_TrackSpan(table: table, source: everything, target: everything)]
        }
        return []
    }

    /// Samples as stored, from the tables or (for files AndroidKit can't read itself) from Android's extractor.
    static func passthrough(track: AVAssetTrack, spans: [_TrackSpan], range: CMTimeRange) throws -> any _SampleProducer {
        if !spans.isEmpty || track is _EditedTrack { return _TableProducer(spans: spans, range: range, references: false) }
        guard let url = track.asset?._source else { throw _readerError("The track has no media to read") }
        if let producer = _MediaCodecs.extractorProducer(url: url, trackIndex: Int(track.trackID) - 1, range: range) { return producer }
        throw _readerError("AndroidKit reads samples of MP4, QuickTime, WAVE, AIFF and CAF files itself, and of other local files with Android's MediaExtractor")
    }
}

/// Samples from sample tables, in decode order, retimed onto the track's timeline.
final class _TableProducer: _SampleProducer {
    let spans: [_TrackSpan]
    let range: CMTimeRange
    let references: Bool
    private var spanIndex = -1
    private var index = 0
    private var end = 0
    /// For linear PCM: the frames of the current sample to skip at its start, and the frames to hand out.
    private var clipStart: Int64 = .min
    private var clipEnd: Int64 = .max

    init(spans: [_TrackSpan], range: CMTimeRange, references: Bool) {
        self.spans = spans
        self.range = range
        self.references = references
    }

    /// Moves to the next span that overlaps the range; false at the end.
    private func advanceSpan() -> Bool {
        while true {
            spanIndex += 1
            guard spanIndex < spans.count else { return false }
            let span = spans[spanIndex]
            let wanted = span.target.intersection(range)
            guard !wanted.isEmpty, wanted.duration > .zero || !wanted.duration.isNumeric else { continue }
            let table = span.table
            guard !table.samples.isEmpty else { continue }
            let from = span.sourceTime(wanted.start), to = wanted.end.isNumeric ? span.sourceTime(wanted.end) : .positiveInfinity
            clipStart = table.mediaValue(from)
            clipEnd = to.isNumeric ? table.mediaValue(to) : .max
            guard var first = table.sampleIndex(presentationTime: from) else { continue }
            if table.mediaType == .video || table.samples[first].isSync == false { first = table.syncSample(atOrBefore: first) }
            // Encoded audio with priming starts that far earlier, so a decoder has the packets it needs; the
            // buffers say how much to trim.
            if table.mediaType == .audio, !table.isPCM, table.mediaTimeShift > 0,
               let pre = table.sampleIndex(decodeTime: table.time(max(clipStart - table.mediaTimeShift, table.samples[0].decodeTime))) {
                first = min(first, pre)
            }
            // Samples that decode before the first one but show inside the range stay in.
            var last = table.samples.count
            if clipEnd != .max, let after = table.sampleIndex(decodeTime: to) {
                last = after + 1
                if table.samples[after].decodeTime >= clipEnd && table.samples[after].presentationTime >= clipEnd { last = after }
            }
            index = first
            end = max(first, last)
            if index < end { return true }
        }
    }

    func next() throws -> CMSampleBuffer? {
        while true {
            if spanIndex < 0 || index >= end {
                guard advanceSpan() else { return nil }
            }
            let span = spans[spanIndex]
            let table = span.table
            if table.isPCM {
                let s = table.samples[index]
                index += 1
                if let buffer = try pcm(s, table: table, span: span) { return buffer }
                continue
            }
            if table.mediaType == .audio && !references {
                return try audioPackets(table: table, span: span)
            }
            let i = index
            index += 1
            return try single(i, table: table, span: span)
        }
    }

    private func timing(_ i: Int, _ table: _SampleTable, _ span: _TrackSpan) -> CMSampleTimingInfo {
        let s = table.samples[i]
        let pts = span.targetTime(table.time(s.presentationTime))
        let dts = s.compositionOffset != 0 ? span.targetTime(table.time(s.decodeTime)) : CMTime.invalid
        let duration = CMTime(value: Int64((Double(s.duration) * span.scale).rounded()), timescale: table.timescale)
        return CMSampleTimingInfo(duration: duration, presentationTimeStamp: pts, decodeTimeStamp: dts)
    }

    private func single(_ i: Int, table: _SampleTable, span: _TrackSpan) throws -> CMSampleBuffer {
        let s = table.samples[i]
        let format = table.formats[s.format]
        let buffer: CMSampleBuffer
        if references {
            buffer = try CMSampleBuffer(dataBuffer: nil, formatDescription: format, numSamples: 1, sampleTimings: [timing(i, table, span)],
                                        sampleSizes: [s.size])
            buffer.attachments[kCMSampleBufferAttachmentKey_SampleReferenceURL as String] = .shouldPropagate(table.url as NSURL)
            buffer.attachments[kCMSampleBufferAttachmentKey_SampleReferenceByteOffset as String] = .shouldPropagate(NSNumber(value: s.offset))
        } else {
            buffer = try CMSampleBuffer(dataBuffer: _blockBuffer(table.data(of: i)), formatDescription: format, numSamples: 1,
                                        sampleTimings: [timing(i, table, span)], sampleSizes: [s.size])
        }
        _attachDependencies(buffer, sample: s, mediaType: table.mediaType)
        return buffer
    }

    /// Encoded audio: the packets of one chunk (as far as the range goes) in one buffer.
    private func audioPackets(table: _SampleTable, span: _TrackSpan) throws -> CMSampleBuffer {
        let first = index
        let chunk = table.samples[first].chunk
        let format = table.samples[first].format
        var last = first
        while last + 1 < end, table.samples[last + 1].chunk == chunk, table.samples[last + 1].format == format,
              table.samples[last + 1].offset == table.samples[last].offset + Int64(table.samples[last].size), last - first < 255 {
            last += 1
        }
        index = last + 1
        let data = try table.read(offset: table.samples[first].offset,
                                  count: Int(table.samples[last].offset - table.samples[first].offset) + table.samples[last].size)
        var packets: [AudioStreamPacketDescription] = []
        var timings: [CMSampleTimingInfo] = []
        var sizes: [Int] = []
        for i in first...last {
            let s = table.samples[i]
            packets.append(AudioStreamPacketDescription(mStartOffset: s.offset - table.samples[first].offset, mVariableFramesInPacket: 0,
                                                        mDataByteSize: UInt32(s.size)))
            timings.append(timing(i, table, span))
            sizes.append(s.size)
        }
        let buffer = try CMSampleBuffer(dataBuffer: _blockBuffer(data), formatDescription: table.formats[format], numSamples: packets.count,
                                        presentationTimeStamp: timings[0].presentationTimeStamp, packetDescriptions: packets)
        // The frames outside the range (priming, padding or the range's own ends), as trim attachments.
        if !references, table.mediaTimeShift > 0 || clipEnd != .max {
            let startTicks = table.samples[first].decodeTime, endTicks = table.samples[last].decodeTime + table.samples[last].duration
            let length = endTicks - startTicks
            let head = max(0, min(clipStart - startTicks, length))
            let tail = clipEnd == .max ? 0 : max(0, min(endTicks - clipEnd, length - head))
            func time(_ ticks: Int64) -> CMTime { CMTime(value: Int64((Double(ticks) * span.scale).rounded()), timescale: table.timescale) }
            if head > 0 { buffer.attachments[kCMSampleBufferAttachmentKey_TrimDurationAtStart as String] = .shouldPropagate(CMTimeCopyAsDictionary(time(head), allocator: nil)!) }
            if tail > 0 { buffer.attachments[kCMSampleBufferAttachmentKey_TrimDurationAtEnd as String] = .shouldPropagate(CMTimeCopyAsDictionary(time(tail), allocator: nil)!) }
        }
        return buffer
    }

    /// Linear PCM: the frames of the run inside the range.
    private func pcm(_ s: _SampleTable.Sample, table: _SampleTable, span: _TrackSpan) throws -> CMSampleBuffer? {
        let frameTicks = max(s.duration / Int64(max(s.frames, 1)), 1)
        var skip = 0, count = s.frames
        if clipStart > s.decodeTime { skip = Int((clipStart - s.decodeTime) / frameTicks) }
        if clipEnd != .max, clipEnd < s.decodeTime + s.duration { count = Int((clipEnd - s.decodeTime + frameTicks - 1) / frameTicks) }
        count = min(count, s.frames) - skip
        guard count > 0 else { return nil }
        let bpf = max(table.bytesPerFrame, 1)
        let format = table.formats[s.format]
        let pts = span.targetTime(table.time(s.decodeTime + Int64(skip) * frameTicks))
        if references {
            let timing = CMSampleTimingInfo(duration: CMTime(value: frameTicks, timescale: table.timescale), presentationTimeStamp: pts, decodeTimeStamp: .invalid)
            let buffer = try CMSampleBuffer(dataBuffer: nil, formatDescription: format, numSamples: count, sampleTimings: [timing], sampleSizes: [bpf])
            buffer.attachments[kCMSampleBufferAttachmentKey_SampleReferenceURL as String] = .shouldPropagate(table.url as NSURL)
            buffer.attachments[kCMSampleBufferAttachmentKey_SampleReferenceByteOffset as String] = .shouldPropagate(NSNumber(value: s.offset + Int64(skip * bpf)))
            return buffer
        }
        let data = try table.read(offset: s.offset + Int64(skip * bpf), count: count * bpf)
        return try CMSampleBuffer(dataBuffer: _blockBuffer(data), formatDescription: format, numSamples: count, presentationTimeStamp: pts,
                                  packetDescriptions: [])
    }
}

/// The sample's sync and dependency attachments, as iOS sets them on video samples.
func _attachDependencies(_ buffer: CMSampleBuffer, sample s: _SampleTable.Sample, mediaType: AVMediaType) {
    guard mediaType == .video else { return }
    let attachments = buffer.sampleAttachments[0]
    if !s.isSync { attachments[.notSync] = true }
    let dependsOn = s.dependency >> 4 & 3, dependedOn = s.dependency >> 2 & 3
    if dependsOn != 0 { attachments[.dependsOnOthers] = dependsOn == 1 }
    if dependedOn != 0 { attachments[.isDependedOnByOthers] = dependedOn == 1 }
}

// MARK: Decoded audio

/// Audio as linear PCM in the settings' format: linear PCM converted in Swift, other codecs decoded on Android.
final class _DecodedAudioProducer: _SampleProducer {
    private let sources: [any _PCMSource]
    private var current = 0
    let output: AudioStreamBasicDescription
    let format: CMFormatDescription
    private var resampler: _StreamResampler?
    private var resamplerRate: Double = 0
    private var nextTime: CMTime?

    init(track: AVAssetTrack, spans: [_TrackSpan], range: CMTimeRange, settings: [String: Any]) throws {
        var sources: [any _PCMSource] = []
        if spans.isEmpty {
            guard let url = track.asset?._source, let source = _MediaCodecs.decoder(url: url, trackIndex: Int(track.trackID) - 1,
                                                                                     table: nil, span: nil, range: range) else {
                throw _readerError("Decoding this audio needs Android's MediaCodec", code: .decoderNotFound)
            }
            sources.append(source)
        }
        for span in spans {
            let wanted = span.target.intersection(range)
            guard !wanted.isEmpty else { continue }
            if span.table.isPCM {
                sources.append(_TablePCMSource(span: span, range: wanted))
            } else {
                let index = _SampleTables.tables(for: span.table.url)?.firstIndex { $0 === span.table } ?? 0
                guard let source = _MediaCodecs.decoder(url: span.table.url, trackIndex: index, table: span.table, span: span, range: wanted) else {
                    throw _readerError("Decoding \(span.table.formats.first.map { String(describing: $0.mediaSubType) } ?? "this audio") needs Android's MediaCodec",
                                       code: .decoderNotFound)
                }
                sources.append(source)
            }
        }
        self.sources = sources
        let sourceFormat = sources.first?.sourceFormat ?? spans.first?.table.formats.first?.audioStreamBasicDescription
        output = _PCMCodec.format(settings: settings, source: sourceFormat.map { d in
            var p = d; if p.mFormatID != kAudioFormatLinearPCM { p.mBitsPerChannel = 16 }; return p
        })
        format = try CMFormatDescription(audioStreamBasicDescription: output, layoutSize: 0, layout: nil, magicCookie: nil)
    }

    func next() throws -> CMSampleBuffer? {
        while current < sources.count {
            let source = sources[current]
            if let chunk = try source.read() {
                if resampler == nil || resamplerRate != source.sampleRate {
                    resampler = _StreamResampler(from: source.sampleRate, to: output.mSampleRate)
                    resamplerRate = source.sampleRate
                }
                let mapped = _PCMCodec.remap(chunk.samples, to: Int(output.mChannelsPerFrame))
                let resampled = resampler!.process(mapped)
                let frames = resampled.first?.count ?? 0
                if nextTime == nil || abs((chunk.time - nextTime!).seconds) > 0.05 {
                    nextTime = CMTimeConvertScale(chunk.time, timescale: Int32(output.mSampleRate), method: .default)
                }
                guard frames > 0 else { continue }
                let pts = nextTime!
                nextTime = pts + CMTime(value: Int64(frames), timescale: Int32(output.mSampleRate))
                return try CMSampleBuffer(dataBuffer: _blockBuffer(_PCMCodec.encode(resampled, output)), formatDescription: format, numSamples: frames,
                                          presentationTimeStamp: pts, packetDescriptions: [])
            }
            current += 1
            resampler = nil
        }
        return nil
    }
}

/// A chunk of decoded audio: each channel's samples, and when the first plays on the track.
struct _PCMChunk {
    var samples: [[Float]]
    var time: CMTime
}

protocol _PCMSource: AnyObject {
    var sourceFormat: AudioStreamBasicDescription? { get }
    var sampleRate: Double { get }
    func read() throws -> _PCMChunk?
}

/// Linear PCM from a table, trimmed to the range.
final class _TablePCMSource: _PCMSource {
    let producer: _TableProducer
    let asbd: AudioStreamBasicDescription

    init(span: _TrackSpan, range: CMTimeRange) {
        producer = _TableProducer(spans: [span], range: range, references: false)
        asbd = span.table.formats.first?.audioStreamBasicDescription ?? _PCMCodec.make(rate: 44100, channels: 2, bits: 16, float: false)
    }

    var sourceFormat: AudioStreamBasicDescription? { asbd }
    var sampleRate: Double { asbd.mSampleRate }

    func read() throws -> _PCMChunk? {
        guard let buffer = try producer.next() else { return nil }
        let data = try buffer.dataBuffer?.dataBytes() ?? Data()
        let d = buffer.formatDescription?.audioStreamBasicDescription ?? asbd
        return _PCMChunk(samples: _PCMCodec.decode(data, d, frames: buffer.numSamples), time: buffer.presentationTimeStamp)
    }
}

// MARK: Mixing

/// Audio tracks decoded, mixed with the mix's volumes, in the settings' format.
final class _MixProducer: _SampleProducer {
    private struct Input {
        var producer: _DecodedAudioProducer
        var parameters: AVAudioMixInputParameters?
        var pending: [[Float]] = []
        var pendingTime: CMTime = .zero
        var done = false
    }

    private var inputs: [Input]
    let output: AudioStreamBasicDescription
    let format: CMFormatDescription
    private let floatFormat: AudioStreamBasicDescription
    private var time: CMTime
    private let end: CMTime
    private let block = 4096

    init(tracks: [AVAssetTrack], range: CMTimeRange, settings: [String: Any], mix: AVAudioMix?) throws {
        let first = try _ReaderSource.spans(for: tracks[0]).first?.table.formats.first?.audioStreamBasicDescription
        var out = _PCMCodec.format(settings: settings, source: first.map { d in
            var p = d; p.mBitsPerChannel = 32; p.mFormatFlags = kAudioFormatFlagIsFloat; return p
        })
        if settings.isEmpty {
            out = _PCMCodec.make(rate: first?.mSampleRate ?? 44100, channels: max(first?.mChannelsPerFrame ?? 2, 1), bits: 32, float: true)
        }
        output = out
        floatFormat = _PCMCodec.make(rate: out.mSampleRate, channels: out.mChannelsPerFrame, bits: 32, float: true, planar: true)
        let floatSettings: [String: Any] = [AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: out.mSampleRate,
                                            AVNumberOfChannelsKey: out.mChannelsPerFrame, AVLinearPCMBitDepthKey: 32,
                                            AVLinearPCMIsFloatKey: true, AVLinearPCMIsNonInterleaved: true]
        inputs = try tracks.map { track in
            Input(producer: try _DecodedAudioProducer(track: track, spans: try _ReaderSource.spans(for: track), range: range, settings: floatSettings),
                  parameters: mix?.inputParameters.first { $0.trackID == track.trackID })
        }
        format = try CMFormatDescription(audioStreamBasicDescription: out, layoutSize: 0, layout: nil, magicCookie: nil)
        time = range.start.isNumeric ? range.start : .zero
        let longest = tracks.map { $0.timeRange.end }.max() ?? .zero
        end = range.end.isNumeric ? min(range.end, longest) : longest
    }

    private func fill(_ i: Int, upTo frames: Int) throws {
        while inputs[i].pending.first.map({ $0.count < frames }) ?? true, !inputs[i].done {
            guard let buffer = try inputs[i].producer.next() else { inputs[i].done = true; break }
            let data = try buffer.dataBuffer?.dataBytes() ?? Data()
            let samples = _PCMCodec.decode(data, floatFormat, frames: buffer.numSamples)
            if inputs[i].pending.isEmpty {
                // Silence before the track's first sample.
                let gap = max(0, Int(((buffer.presentationTimeStamp - time).seconds * output.mSampleRate).rounded()))
                inputs[i].pending = samples.map { [Float](repeating: 0, count: gap) + $0 }
            } else {
                for c in samples.indices where c < inputs[i].pending.count { inputs[i].pending[c] += samples[c] }
            }
        }
    }

    func next() throws -> CMSampleBuffer? {
        let remaining = Int(((end - time).seconds * output.mSampleRate).rounded())
        guard remaining > 0 else { return nil }
        let frames = min(block, remaining)
        let channels = Int(output.mChannelsPerFrame)
        var mixed = [[Float]](repeating: [Float](repeating: 0, count: frames), count: channels)
        var any = false
        for i in inputs.indices {
            try fill(i, upTo: frames)
            guard let first = inputs[i].pending.first, !first.isEmpty else { continue }
            any = true
            let n = min(frames, first.count)
            for f in 0..<n {
                let t = time + CMTime(value: Int64(f), timescale: Int32(output.mSampleRate))
                let volume = inputs[i].parameters?._volume(at: t) ?? 1
                for c in 0..<channels { mixed[c][f] += inputs[i].pending[min(c, inputs[i].pending.count - 1)][f] * volume }
            }
            for c in inputs[i].pending.indices { inputs[i].pending[c].removeFirst(min(n, inputs[i].pending[c].count)) }
        }
        guard any || inputs.contains(where: { !$0.done }) else { return nil }
        let pts = time
        time = time + CMTime(value: Int64(frames), timescale: Int32(output.mSampleRate))
        return try CMSampleBuffer(dataBuffer: _blockBuffer(_PCMCodec.encode(mixed, output)), formatDescription: format, numSamples: frames,
                                  presentationTimeStamp: pts, packetDescriptions: [])
    }
}
