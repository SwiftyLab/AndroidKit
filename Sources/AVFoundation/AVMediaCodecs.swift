// The NDK's MediaExtractor and MediaCodec for AVAssetReader and AVAssetWriter: samples of files AndroidKit can't
// parse itself, encoded audio decoded to linear PCM, and linear PCM encoded to AAC. Hosts have no codecs, so these
// return nil there and the reader and writer fail with AVError.decoderNotFound or .encoderNotFound.
import Foundation
#if canImport(Android)
import Android
#endif
import CoreMedia
#if os(Android)
@_implementationOnly import CAndroidMedia
#endif

/// Encodes linear PCM into packets.
protocol _PacketEncoder: AnyObject {
    /// The encoded format, once the encoder has said (it has after the first packet).
    var formatDescription: CMFormatDescription? { get }
    /// Encodes interleaved 16-bit frames; returns the packets that are ready.
    func encode(interleavedInt16 data: Data, frames: Int) throws -> [Data]
    /// Drains the encoder.
    func finish() throws -> [Data]
    /// The frames of encoder delay at the start of the packets (priming), which players skip.
    var primingFrames: Int { get }
}

enum _MediaCodecs {
    /// An AAC encoder, the test's or the platform's.
    nonisolated(unsafe) static var makeAACEncoder: ((_ sampleRate: Double, _ channels: Int, _ bitRate: Int) -> (any _PacketEncoder)?)? = nil

    static func aacEncoder(sampleRate: Double, channels: Int, bitRate: Int) -> (any _PacketEncoder)? {
        if let make = makeAACEncoder { return make(sampleRate, channels, bitRate) }
        #if os(Android)
        return _NDKAACEncoder(sampleRate: sampleRate, channels: channels, bitRate: bitRate)
        #else
        return nil
        #endif
    }

    static func extractorProducer(url: URL, trackIndex: Int, range: CMTimeRange) -> (any _SampleProducer)? {
        #if os(Android)
        return _NDKExtractorProducer(url: url, trackIndex: trackIndex, range: range)
        #else
        return nil
        #endif
    }

    static func decoder(url: URL, trackIndex: Int, table: _SampleTable?, span: _TrackSpan?, range: CMTimeRange) -> (any _PCMSource)? {
        #if os(Android)
        return _NDKAudioDecoder(url: url, trackIndex: trackIndex, table: table, span: span, range: range)
        #else
        return nil
        #endif
    }

    /// An MPEG-4 elementary stream descriptor around an AAC AudioSpecificConfig: the magic cookie iOS gives AAC.
    static func esDescriptor(audioSpecificConfig asc: Data, bitRate: Int = 0) -> Data {
        func descriptor(_ tag: UInt8, _ body: Data) -> Data {
            var d = Data([tag])
            let n = body.count
            d += [0x80 | UInt8(n >> 21 & 0x7F), 0x80 | UInt8(n >> 14 & 0x7F), 0x80 | UInt8(n >> 7 & 0x7F), UInt8(n & 0x7F)]
            return d + body
        }
        var config = Data([0x40, 0x15, 0, 0, 0])
        let rate = UInt32(max(bitRate, 0))
        for _ in 0..<2 { config += withUnsafeBytes(of: rate.bigEndian, Array.init) }
        config += descriptor(0x05, asc)
        return descriptor(0x03, Data([0, 0, 0]) + descriptor(0x04, config) + descriptor(0x06, Data([0x02])))
    }

    /// The AudioSpecificConfig inside an elementary stream descriptor.
    static func audioSpecificConfig(esDescriptor data: Data) -> Data? {
        let bytes = [UInt8](data)
        var i = 0
        func length() -> Int {
            var n = 0
            for _ in 0..<4 where i < bytes.count {
                let b = bytes[i]; i += 1
                n = n << 7 | Int(b & 0x7F)
                if b & 0x80 == 0 { break }
            }
            return n
        }
        while i < bytes.count {
            let tag = bytes[i]; i += 1
            let n = length()
            switch tag {
            case 0x03: i += 3 // ES_ID and flags; the descriptors inside follow.
            case 0x04: i += 13
            case 0x05: return i + n <= bytes.count ? Data(bytes[i..<i + n]) : nil
            default: i += n
            }
        }
        return nil
    }
}

#if os(Android)

private func _openForReading(_ url: URL) -> (fd: Int32, size: Int64)? {
    let fd = open(url.path, O_RDONLY)
    guard fd >= 0 else { return nil }
    let size = lseek(fd, 0, SEEK_END)
    return (fd, Int64(size))
}

/// MediaExtractor on one track of a local file.
private final class _Extractor {
    let extractor: OpaquePointer
    let fd: Int32
    let format: OpaquePointer
    let mime: String

    init?(url: URL, trackIndex: Int) {
        guard let (fd, size) = _openForReading(url) else { return nil }
        guard let e = AMediaExtractor_new() else { close(fd); return nil }
        guard AMediaExtractor_setDataSourceFd(e, fd, 0, off64_t(size)) == AMEDIA_OK, trackIndex >= 0,
              trackIndex < Int(AMediaExtractor_getTrackCount(e)), let f = AMediaExtractor_getTrackFormat(e, Int(trackIndex)) else {
            AMediaExtractor_delete(e); close(fd)
            return nil
        }
        var m: UnsafePointer<CChar>?
        guard AMediaFormat_getString(f, AMEDIAFORMAT_KEY_MIME, &m), let m else {
            AMediaFormat_delete(f); AMediaExtractor_delete(e); close(fd)
            return nil
        }
        extractor = e
        self.fd = fd
        format = f
        mime = String(cString: m)
        AMediaExtractor_selectTrack(e, Int(trackIndex))
    }

    deinit {
        AMediaFormat_delete(format)
        AMediaExtractor_delete(extractor)
        close(fd)
    }

    func int(_ key: UnsafePointer<CChar>) -> Int32? {
        var v: Int32 = 0
        return AMediaFormat_getInt32(format, key, &v) ? v : nil
    }

    func buffer(_ key: String) -> Data? {
        var data: UnsafeMutableRawPointer?
        var size = 0
        guard AMediaFormat_getBuffer(format, key, &data, &size), let data, size > 0 else { return nil }
        return Data(bytes: data, count: size)
    }

    func seek(_ time: CMTime) {
        guard time.isNumeric, time > .zero else { return }
        AMediaExtractor_seekTo(extractor, Int64(time.seconds * 1_000_000), AMEDIAEXTRACTOR_SEEK_PREVIOUS_SYNC)
    }

    /// A format description of the track, as far as the extractor describes it.
    func formatDescription() -> CMFormatDescription? {
        if mime.hasPrefix("audio/") {
            let rate = Double(int(AMEDIAFORMAT_KEY_SAMPLE_RATE) ?? 44100)
            let channels = UInt32(int(AMEDIAFORMAT_KEY_CHANNEL_COUNT) ?? 2)
            let id = _AudioCodec.formatID(mime: mime)
            var d = AudioStreamBasicDescription(mSampleRate: rate, mFormatID: id, mFormatFlags: 0, mBytesPerPacket: 0,
                                                mFramesPerPacket: AVAudioFormat._framesPerPacket(id), mBytesPerFrame: 0,
                                                mChannelsPerFrame: channels, mBitsPerChannel: 0, mReserved: 0)
            if id == kAudioFormatLinearPCM { d = _PCMCodec.make(rate: rate, channels: channels, bits: 16, float: false) }
            let cookie = buffer("csd-0").map { id == kAudioFormatMPEG4AAC ? _MediaCodecs.esDescriptor(audioSpecificConfig: $0) : $0 }
            return try? CMFormatDescription(audioStreamBasicDescription: d, layoutSize: 0, layout: nil, magicCookie: cookie)
        }
        if mime.hasPrefix("video/") {
            func units(_ d: Data?) -> [Data] {
                guard let d else { return [] }
                // Annex B: parameter sets separated by 00 00 01 or 00 00 00 01.
                var out: [Data] = [], start = -1
                let b = [UInt8](d)
                var i = 0
                while i + 2 < b.count {
                    if b[i] == 0, b[i + 1] == 0, b[i + 2] == 1 {
                        if start >= 0 { var e = i; while e > start, b[e - 1] == 0 { e -= 1 }; out.append(Data(b[start..<e])) }
                        i += 3; start = i
                    } else { i += 1 }
                }
                if start >= 0, start < b.count { out.append(Data(b[start...])) }
                return out
            }
            let sets = units(buffer("csd-0")) + units(buffer("csd-1"))
            if mime == "video/avc", !sets.isEmpty, let d = try? CMFormatDescription(h264ParameterSets: sets) { return d }
            if mime == "video/hevc", !sets.isEmpty, let d = try? CMFormatDescription(hevcParameterSets: units(buffer("csd-0"))) { return d }
            let code = _AssetInfo.fourCC(forMIME: mime) ?? "vide"
            return try? CMFormatDescription(videoCodecType: CMFormatDescription.MediaSubType(string: code),
                                            width: Int(int(AMEDIAFORMAT_KEY_WIDTH) ?? 0), height: Int(int(AMEDIAFORMAT_KEY_HEIGHT) ?? 0))
        }
        return try? CMFormatDescription(mediaType: CMFormatDescription.MediaType(string: mime.hasPrefix("text/") ? "sbtl" : "meta"),
                                        mediaSubType: CMFormatDescription.MediaSubType(string: "    "))
    }
}

/// The samples of a track as MediaExtractor gives them.
final class _NDKExtractorProducer: _SampleProducer {
    private let source: _Extractor
    private let format: CMFormatDescription
    private let end: CMTime
    private let isVideo: Bool
    private var scratch = [UInt8](repeating: 0, count: 1 << 20)

    init?(url: URL, trackIndex: Int, range: CMTimeRange) {
        guard let source = _Extractor(url: url, trackIndex: trackIndex), let format = source.formatDescription() else { return nil }
        self.source = source
        self.format = format
        isVideo = source.mime.hasPrefix("video/")
        end = range.end
        source.seek(range.start)
    }

    func next() throws -> CMSampleBuffer? {
        let e = source.extractor
        let size = Int(AMediaExtractor_getSampleSize(e))
        guard size >= 0 else { return nil }
        let us = AMediaExtractor_getSampleTime(e)
        let time = CMTime(value: us, timescale: 1_000_000)
        if end.isNumeric, time >= end { return nil }
        if scratch.count < size { scratch = [UInt8](repeating: 0, count: size) }
        let n = scratch.withUnsafeMutableBufferPointer { AMediaExtractor_readSampleData(e, $0.baseAddress, size) }
        let flags = AMediaExtractor_getSampleFlags(e)
        AMediaExtractor_advance(e)
        guard n >= 0 else { return nil }
        let data = Data(scratch[0..<Int(n)])
        let nextUs = AMediaExtractor_getSampleTime(e)
        let duration = nextUs > us ? CMTime(value: nextUs - us, timescale: 1_000_000) : CMTime.invalid
        let buffer = try CMSampleBuffer(dataBuffer: _blockBuffer(data), formatDescription: format, numSamples: 1,
                                        sampleTimings: [CMSampleTimingInfo(duration: duration, presentationTimeStamp: time, decodeTimeStamp: .invalid)],
                                        sampleSizes: [Int(n)])
        if isVideo, flags & UInt32(AMEDIAEXTRACTOR_SAMPLE_FLAG_SYNC) == 0 { buffer.sampleAttachments[0][.notSync] = true }
        return buffer
    }
}

/// An audio track decoded by MediaCodec into float samples, trimmed to a range of the track.
final class _NDKAudioDecoder: _PCMSource {
    private let source: _Extractor
    private let codec: OpaquePointer
    private let span: _TrackSpan?
    private let start: CMTime   // media times
    private let end: CMTime
    private var rate: Double
    private var channels: Int
    private var isFloat = false
    private var inputDone = false
    private var outputDone = false
    /// Packets from AndroidKit's sample table (so times, priming included, are the table's), from `next` on.
    private let table: _SampleTable?
    private var next = 0
    /// Added to input times so priming packets (before zero) keep their times through the codec.
    private static let biasUs: Int64 = 10_000_000

    init?(url: URL, trackIndex: Int, table: _SampleTable?, span: _TrackSpan?, range: CMTimeRange) {
        guard let source = _Extractor(url: url, trackIndex: trackIndex), source.mime.hasPrefix("audio/"),
              let codec = AMediaCodec_createDecoderByType(source.mime) else { return nil }
        // The table's times already skip the priming: the codec mustn't drop it a second time.
        if table != nil {
            AMediaFormat_setInt32(source.format, "encoder-delay", 0)
            AMediaFormat_setInt32(source.format, "encoder-padding", 0)
        }
        guard AMediaCodec_configure(codec, source.format, nil, nil, 0) == AMEDIA_OK, AMediaCodec_start(codec) == AMEDIA_OK else {
            AMediaCodec_delete(codec)
            return nil
        }
        self.source = source
        self.codec = codec
        self.span = span
        start = span?.sourceTime(range.start) ?? range.start
        end = range.end.isNumeric ? (span?.sourceTime(range.end) ?? range.end) : .positiveInfinity
        rate = Double(source.int(AMEDIAFORMAT_KEY_SAMPLE_RATE) ?? 44100)
        channels = Int(source.int(AMEDIAFORMAT_KEY_CHANNEL_COUNT) ?? 2)
        self.table = table
        if let table, !table.samples.isEmpty {
            // From the packet a priming's length before the start, so the decoder is warmed up at the start.
            let ticks = table.mediaValue(start)
            next = table.sampleIndex(decodeTime: table.time(max(ticks - max(table.mediaTimeShift, 1024), table.samples[0].decodeTime))) ?? 0
        } else {
            source.seek(start)
        }
    }

    /// The next packet's data and time (microseconds, biased), or nil at the end.
    private func nextPacket(into buffer: UnsafeMutablePointer<UInt8>, capacity: Int) -> (size: Int, us: Int64)? {
        if let table {
            guard next < table.samples.count, let data = try? table.data(of: next), data.count <= capacity else { return nil }
            let time = table.time(table.samples[next].presentationTime)
            guard !end.isNumeric || time < end + CMTime(value: 1, timescale: 10) else { return nil }
            next += 1
            data.withUnsafeBytes { buffer.update(from: $0.baseAddress!.assumingMemoryBound(to: UInt8.self), count: data.count) }
            return (data.count, CMTimeConvertScale(time, timescale: 1_000_000, method: .roundHalfAwayFromZero).value + Self.biasUs)
        }
        let n = AMediaExtractor_readSampleData(source.extractor, buffer, capacity)
        let us = AMediaExtractor_getSampleTime(source.extractor)
        guard n >= 0, !end.isNumeric || CMTime(value: us, timescale: 1_000_000) < end + CMTime(value: 1, timescale: 10) else { return nil }
        AMediaExtractor_advance(source.extractor)
        return (Int(n), max(us, 0) + Self.biasUs)
    }

    deinit {
        AMediaCodec_stop(codec)
        AMediaCodec_delete(codec)
    }

    var sourceFormat: AudioStreamBasicDescription? { _PCMCodec.make(rate: rate, channels: UInt32(channels), bits: 16, float: false) }
    var sampleRate: Double { rate }

    func read() throws -> _PCMChunk? {
        var idle = 0
        while !outputDone {
            if !inputDone {
                let index = AMediaCodec_dequeueInputBuffer(codec, 5_000)
                if index >= 0 {
                    var capacity = 0
                    if let buffer = AMediaCodec_getInputBuffer(codec, Int(index), &capacity) {
                        if let packet = nextPacket(into: buffer, capacity: capacity) {
                            AMediaCodec_queueInputBuffer(codec, Int(index), 0, packet.size, UInt64(packet.us), 0)
                        } else {
                            AMediaCodec_queueInputBuffer(codec, Int(index), 0, 0, 0, UInt32(AMEDIACODEC_BUFFER_FLAG_END_OF_STREAM))
                            inputDone = true
                        }
                    }
                }
            }
            var info = AMediaCodecBufferInfo()
            let index = AMediaCodec_dequeueOutputBuffer(codec, &info, 5_000)
            if index == Int(AMEDIACODEC_INFO_OUTPUT_FORMAT_CHANGED) {
                if let f = AMediaCodec_getOutputFormat(codec) {
                    var r: Int32 = 0, c: Int32 = 0, encoding: Int32 = 0
                    if AMediaFormat_getInt32(f, AMEDIAFORMAT_KEY_SAMPLE_RATE, &r), r > 0 { rate = Double(r) }
                    if AMediaFormat_getInt32(f, AMEDIAFORMAT_KEY_CHANNEL_COUNT, &c), c > 0 { channels = Int(c) }
                    if AMediaFormat_getInt32(f, "pcm-encoding", &encoding) { isFloat = encoding == 4 }
                    AMediaFormat_delete(f)
                }
                continue
            }
            guard index >= 0 else {
                idle += 1
                if idle > 400 { throw _readerError("The audio decoder stopped responding", code: .decodeFailed) }
                continue
            }
            idle = 0
            if info.flags & UInt32(AMEDIACODEC_BUFFER_FLAG_END_OF_STREAM) != 0 { outputDone = true }
            var chunk: _PCMChunk?
            var capacity = 0
            if info.size > 0, let buffer = AMediaCodec_getOutputBuffer(codec, Int(index), &capacity) {
                let data = Data(bytes: buffer + Int(info.offset), count: Int(info.size))
                let format = _PCMCodec.make(rate: rate, channels: UInt32(channels), bits: isFloat ? 32 : 16, float: isFloat)
                let frames = Int(info.size) / _PCMCodec.frameBytes(format)
                var samples = _PCMCodec.decode(data, format, frames: frames)
                var time = CMTime(value: info.presentationTimeUs - Self.biasUs, timescale: 1_000_000)
                // Trim to the range, to the frame.
                let skip = max(0, Int(((start - time).seconds * rate).rounded()))
                let keep = end.isNumeric ? max(0, Int(((end - time).seconds * rate).rounded())) : frames
                let upper = min(frames, keep)
                if skip < upper {
                    samples = samples.map { Array($0[skip..<upper]) }
                    time = time + CMTime(value: Int64(skip), timescale: Int32(rate))
                    chunk = _PCMChunk(samples: samples, time: span?.targetTime(time) ?? time)
                } else if end.isNumeric, time >= end {
                    outputDone = true
                }
            }
            AMediaCodec_releaseOutputBuffer(codec, Int(index), false)
            if let chunk { return chunk }
        }
        return nil
    }
}

/// MediaCodec's AAC encoder, handing back its packets.
final class _NDKAACEncoder: _PacketEncoder {
    private let codec: OpaquePointer
    private let rate: Double
    private let channels: Int
    private let bitRate: Int
    private var presentationUs: Int64 = 0
    private(set) var formatDescription: CMFormatDescription?
    /// What the encoder reports as its delay, or the AAC-LC delay of Android's software encoder (FDK).
    private(set) var primingFrames = 2048

    init?(sampleRate: Double, channels: Int, bitRate: Int) {
        guard let c = AMediaCodec_createEncoderByType("audio/mp4a-latm") else { return nil }
        let f = AMediaFormat_new()!
        defer { AMediaFormat_delete(f) }
        AMediaFormat_setString(f, AMEDIAFORMAT_KEY_MIME, "audio/mp4a-latm")
        AMediaFormat_setInt32(f, AMEDIAFORMAT_KEY_SAMPLE_RATE, Int32(sampleRate))
        AMediaFormat_setInt32(f, AMEDIAFORMAT_KEY_CHANNEL_COUNT, Int32(channels))
        AMediaFormat_setInt32(f, AMEDIAFORMAT_KEY_AAC_PROFILE, 2)
        AMediaFormat_setInt32(f, AMEDIAFORMAT_KEY_BIT_RATE, Int32(bitRate))
        AMediaFormat_setInt32(f, AMEDIAFORMAT_KEY_MAX_INPUT_SIZE, 16384)
        guard AMediaCodec_configure(c, f, nil, nil, UInt32(AMEDIACODEC_CONFIGURE_FLAG_ENCODE)) == AMEDIA_OK,
              AMediaCodec_start(c) == AMEDIA_OK else {
            AMediaCodec_delete(c)
            return nil
        }
        codec = c
        rate = sampleRate
        self.channels = channels
        self.bitRate = bitRate
    }

    deinit {
        AMediaCodec_stop(codec)
        AMediaCodec_delete(codec)
    }

    func encode(interleavedInt16 data: Data, frames: Int) throws -> [Data] {
        var out: [Data] = []
        var offset = 0
        let bytesPerFrame = 2 * channels
        var idle = 0
        while offset < data.count {
            let index = AMediaCodec_dequeueInputBuffer(codec, 10_000)
            if index >= 0 {
                var capacity = 0
                guard let buffer = AMediaCodec_getInputBuffer(codec, Int(index), &capacity) else { throw _writerError("The encoder gave no input buffer") }
                let n = min(capacity / bytesPerFrame * bytesPerFrame, data.count - offset)
                data.withUnsafeBytes { buffer.update(from: $0.baseAddress!.assumingMemoryBound(to: UInt8.self) + offset, count: n) }
                AMediaCodec_queueInputBuffer(codec, Int(index), 0, n, UInt64(presentationUs), 0)
                presentationUs += Int64(n / bytesPerFrame) * 1_000_000 / Int64(rate)
                offset += n
                idle = 0
            } else {
                idle += 1
                if idle > 300 { throw _writerError("The AAC encoder stopped taking input", code: .encodeFailed) }
            }
            out += drain(waitUs: 0).packets
        }
        return out
    }

    func finish() throws -> [Data] {
        var out: [Data] = []
        var queued = false
        for _ in 0..<100 where !queued {
            let index = AMediaCodec_dequeueInputBuffer(codec, 10_000)
            if index >= 0 {
                AMediaCodec_queueInputBuffer(codec, Int(index), 0, 0, UInt64(presentationUs), UInt32(AMEDIACODEC_BUFFER_FLAG_END_OF_STREAM))
                queued = true
            }
            out += drain(waitUs: 0).packets
        }
        for _ in 0..<500 {
            let (packets, done) = drain(waitUs: 10_000)
            out += packets
            if done { break }
        }
        return out
    }

    private func drain(waitUs: Int64) -> (packets: [Data], done: Bool) {
        var packets: [Data] = []
        while true {
            var info = AMediaCodecBufferInfo()
            let index = AMediaCodec_dequeueOutputBuffer(codec, &info, waitUs)
            if index == Int(AMEDIACODEC_INFO_OUTPUT_FORMAT_CHANGED) {
                if let f = AMediaCodec_getOutputFormat(codec) {
                    var data: UnsafeMutableRawPointer?
                    var size = 0
                    if AMediaFormat_getBuffer(f, "csd-0", &data, &size), let data, size > 0, formatDescription == nil {
                        setConfig(Data(bytes: data, count: size))
                    }
                    var delay: Int32 = 0
                    if AMediaFormat_getInt32(f, "encoder-delay", &delay), delay > 0 { primingFrames = Int(delay) }
                    AMediaFormat_delete(f)
                }
                continue
            }
            guard index >= 0 else { return (packets, false) }
            let end = info.flags & UInt32(AMEDIACODEC_BUFFER_FLAG_END_OF_STREAM) != 0
            let config = info.flags & UInt32(AMEDIACODEC_BUFFER_FLAG_CODEC_CONFIG) != 0
            var capacity = 0
            if info.size > 0, let buffer = AMediaCodec_getOutputBuffer(codec, Int(index), &capacity) {
                let bytes = Data(bytes: buffer + Int(info.offset), count: Int(info.size))
                if config { if formatDescription == nil { setConfig(bytes) } } else { packets.append(bytes) }
            }
            AMediaCodec_releaseOutputBuffer(codec, Int(index), false)
            if end { return (packets, true) }
        }
    }

    private func setConfig(_ asc: Data) {
        let d = AudioStreamBasicDescription(mSampleRate: rate, mFormatID: kAudioFormatMPEG4AAC, mFormatFlags: 0, mBytesPerPacket: 0,
                                            mFramesPerPacket: 1024, mBytesPerFrame: 0, mChannelsPerFrame: UInt32(channels),
                                            mBitsPerChannel: 0, mReserved: 0)
        formatDescription = try? CMFormatDescription(audioStreamBasicDescription: d, layoutSize: 0, layout: nil,
                                                     magicCookie: _MediaCodecs.esDescriptor(audioSpecificConfig: asc, bitRate: bitRate))
    }
}
#endif
