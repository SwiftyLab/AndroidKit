// Encoded audio through Android's codecs (the NDK's MediaExtractor, MediaCodec and MediaMuxer): files AVAudioFile
// can't read itself are decoded once to a linear PCM WAVE file in the caches folder, and AAC is encoded into MPEG-4
// (`.m4a`, `.mp4`) or ADTS (`.aac`) files. Without the codecs (Linux hosts), encoded files can't be opened.
import Foundation
#if canImport(Android)
import Android
#endif
import CoreMedia
#if os(Android)
@_implementationOnly import CAndroidMedia
#endif

/// Writes linear PCM to an encoded file.
protocol _AudioEncoding: AnyObject {
    /// Encodes interleaved 16-bit frames; false if the codec failed.
    func encode(interleavedInt16 data: Data, frames: Int) -> Bool
    /// Drains the encoder and finishes the file.
    func finish()
}

enum _AudioCodec {
    /// The format ID for a MIME type Android's extractor reports.
    static func formatID(mime: String) -> AudioFormatID {
        switch mime.lowercased() {
        case "audio/mp4a-latm", "audio/aac", "audio/aac-adts": return kAudioFormatMPEG4AAC
        case "audio/mpeg", "audio/mpeg-l3": return kAudioFormatMPEGLayer3
        case "audio/mpeg-l2": return kAudioFormatMPEGLayer2
        case "audio/mpeg-l1": return kAudioFormatMPEGLayer1
        case "audio/flac": return kAudioFormatFLAC
        case "audio/opus": return kAudioFormatOpus
        case "audio/3gpp": return kAudioFormatAMR
        case "audio/amr-wb": return kAudioFormatAMR_WB
        case "audio/g711-alaw": return kAudioFormatALaw
        case "audio/g711-mlaw": return kAudioFormatULaw
        case "audio/ac3": return kAudioFormatAC3
        case "audio/eac3": return kAudioFormatEnhancedAC3
        case "audio/raw": return kAudioFormatLinearPCM
        default: return 0x7672_6273 // 'vrbs', Vorbis and others Core Audio has no ID for
        }
    }

    static func temporaryURL(_ ext: String) -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("AVAudio-\(UUID().uuidString).\(ext)")
    }

    #if os(Android)
    /// Decodes the first audio track of `url` to a 16-bit (or float, as the decoder gives it) WAVE file.
    static func decodeToPCM(_ url: URL) -> (pcmFile: URL, sourceFormat: AVAudioFormat?)? {
        let fd = open(url.path, O_RDONLY)
        guard fd >= 0 else { return nil }
        defer { close(fd) }
        let size = lseek(fd, 0, SEEK_END)
        guard let extractor = AMediaExtractor_new() else { return nil }
        defer { AMediaExtractor_delete(extractor) }
        guard AMediaExtractor_setDataSourceFd(extractor, fd, 0, off64_t(size)) == AMEDIA_OK else { return nil }
        var track: Int = -1
        var format: OpaquePointer?
        var mime = ""
        for i in 0..<Int(AMediaExtractor_getTrackCount(extractor)) {
            guard let f = AMediaExtractor_getTrackFormat(extractor, Int(i)) else { continue }
            var m: UnsafePointer<CChar>?
            if AMediaFormat_getString(f, AMEDIAFORMAT_KEY_MIME, &m), let m, String(cString: m).hasPrefix("audio/") {
                track = i
                format = f
                mime = String(cString: m)
                break
            }
            AMediaFormat_delete(f)
        }
        guard track >= 0, let format else { return nil }
        defer { AMediaFormat_delete(format) }
        var rate: Int32 = 0, channels: Int32 = 0
        _ = AMediaFormat_getInt32(format, AMEDIAFORMAT_KEY_SAMPLE_RATE, &rate)
        _ = AMediaFormat_getInt32(format, AMEDIAFORMAT_KEY_CHANNEL_COUNT, &channels)
        AMediaExtractor_selectTrack(extractor, Int(track))
        guard let codec = AMediaCodec_createDecoderByType(mime) else { return nil }
        defer { AMediaCodec_delete(codec) }
        guard AMediaCodec_configure(codec, format, nil, nil, 0) == AMEDIA_OK, AMediaCodec_start(codec) == AMEDIA_OK else { return nil }
        defer { AMediaCodec_stop(codec) }

        let out = temporaryURL("wav")
        guard FileManager.default.createFile(atPath: out.path, contents: nil), let handle = try? FileHandle(forWritingTo: out) else { return nil }
        var outRate = Double(rate), outChannels = UInt32(max(channels, 1)), isFloat = false
        var frames: Int64 = 0
        func header(_ n: Int64) -> Data {
            let d = AVAudioFormat.pcmDescription(isFloat ? .pcmFormatFloat32 : .pcmFormatInt16, sampleRate: outRate, channels: outChannels, interleaved: true)
            return _PCMContainer(kind: .wave, description: d, dataOffset: 44, frames: n).header(frames: n)
        }
        try? handle.write(contentsOf: header(0))
        var inputDone = false, failed = false
        while true {
            if !inputDone {
                let index = AMediaCodec_dequeueInputBuffer(codec, 10_000)
                if index >= 0 {
                    var capacity = 0
                    if let buffer = AMediaCodec_getInputBuffer(codec, Int(index), &capacity) {
                        let n = AMediaExtractor_readSampleData(extractor, buffer, capacity)
                        if n < 0 {
                            AMediaCodec_queueInputBuffer(codec, Int(index), 0, 0, 0, UInt32(AMEDIACODEC_BUFFER_FLAG_END_OF_STREAM))
                            inputDone = true
                        } else {
                            AMediaCodec_queueInputBuffer(codec, Int(index), 0, Int(n), UInt64(max(AMediaExtractor_getSampleTime(extractor), 0)), 0)
                            AMediaExtractor_advance(extractor)
                        }
                    }
                }
            }
            var info = AMediaCodecBufferInfo()
            let index = AMediaCodec_dequeueOutputBuffer(codec, &info, 10_000)
            if index >= 0 {
                var capacity = 0
                if info.size > 0, let buffer = AMediaCodec_getOutputBuffer(codec, Int(index), &capacity) {
                    let bytes = Data(bytes: buffer + Int(info.offset), count: Int(info.size))
                    try? handle.write(contentsOf: bytes)
                    frames += Int64(info.size) / Int64((isFloat ? 4 : 2) * Int(outChannels))
                }
                AMediaCodec_releaseOutputBuffer(codec, Int(index), false)
                if info.flags & UInt32(AMEDIACODEC_BUFFER_FLAG_END_OF_STREAM) != 0 { break }
            } else if index == Int(AMEDIACODEC_INFO_OUTPUT_FORMAT_CHANGED) {
                if let f = AMediaCodec_getOutputFormat(codec) {
                    var r: Int32 = 0, c: Int32 = 0, encoding: Int32 = 2
                    if AMediaFormat_getInt32(f, AMEDIAFORMAT_KEY_SAMPLE_RATE, &r), r > 0 { outRate = Double(r) }
                    if AMediaFormat_getInt32(f, AMEDIAFORMAT_KEY_CHANNEL_COUNT, &c), c > 0 { outChannels = UInt32(c) }
                    if AMediaFormat_getInt32(f, "pcm-encoding", &encoding) { isFloat = encoding == 4 }
                    AMediaFormat_delete(f)
                }
            } else if index != Int(AMEDIACODEC_INFO_TRY_AGAIN_LATER) && index != Int(AMEDIACODEC_INFO_OUTPUT_BUFFERS_CHANGED) {
                failed = true
                break
            }
        }
        try? handle.seek(toOffset: 0)
        try? handle.write(contentsOf: header(frames))
        try? handle.close()
        guard !failed, outRate > 0 else {
            try? FileManager.default.removeItem(at: out)
            return nil
        }
        let id = formatID(mime: mime)
        var source = AudioStreamBasicDescription(mSampleRate: Double(rate > 0 ? rate : Int32(outRate)), mFormatID: id, mFormatFlags: 0,
                                                 mBytesPerPacket: 0, mFramesPerPacket: AVAudioFormat._framesPerPacket(id), mBytesPerFrame: 0,
                                                 mChannelsPerFrame: UInt32(max(channels, 1)), mBitsPerChannel: 0, mReserved: 0)
        return (out, AVAudioFormat(streamDescription: &source))
    }

    /// An AAC encoder writing `url` (MPEG-4, or ADTS for `.aac`).
    static func encoder(to url: URL, settings: [String: Any], format: AudioStreamBasicDescription) -> (any _AudioEncoding)? {
        guard [kAudioFormatMPEG4AAC, kAudioFormatMPEG4AAC_HE, kAudioFormatMPEG4AAC_HE_V2, kAudioFormatMPEG4AAC_LD,
               kAudioFormatMPEG4AAC_ELD].contains(format.mFormatID) else { return nil }
        return _AACEncoder(url: url, settings: settings, format: format)
    }
    #else
    static func decodeToPCM(_ url: URL) -> (pcmFile: URL, sourceFormat: AVAudioFormat?)? { nil }
    static func encoder(to url: URL, settings: [String: Any], format: AudioStreamBasicDescription) -> (any _AudioEncoding)? { nil }
    #endif
}

#if os(Android)
/// MediaCodec's AAC encoder, into MediaMuxer's MPEG-4 writer or ADTS frames written here.
final class _AACEncoder: _AudioEncoding {
    private let codec: OpaquePointer
    private var muxer: OpaquePointer?
    private var adts: FileHandle?
    private var fd: Int32 = -1
    private var track: Int = -1
    private let rate: Int32, channels: Int32, profile: Int32
    private var presentationUs: Int64 = 0
    private var failed = false

    init?(url: URL, settings: [String: Any], format: AudioStreamBasicDescription) {
        rate = Int32(format.mSampleRate)
        channels = Int32(format.mChannelsPerFrame)
        profile = format.mFormatID == kAudioFormatMPEG4AAC_HE ? 5 : format.mFormatID == kAudioFormatMPEG4AAC_HE_V2 ? 29
            : format.mFormatID == kAudioFormatMPEG4AAC_ELD ? 39 : format.mFormatID == kAudioFormatMPEG4AAC_LD ? 23 : 2
        guard let c = AMediaCodec_createEncoderByType("audio/mp4a-latm") else { return nil }
        codec = c
        let f = AMediaFormat_new()!
        defer { AMediaFormat_delete(f) }
        AMediaFormat_setString(f, AMEDIAFORMAT_KEY_MIME, "audio/mp4a-latm")
        AMediaFormat_setInt32(f, AMEDIAFORMAT_KEY_SAMPLE_RATE, rate)
        AMediaFormat_setInt32(f, AMEDIAFORMAT_KEY_CHANNEL_COUNT, channels)
        AMediaFormat_setInt32(f, AMEDIAFORMAT_KEY_AAC_PROFILE, profile)
        let quality = AVAudioFormat.number(settings[AVEncoderAudioQualityKey]).map { Int($0) } ?? AVAudioQuality.medium.rawValue
        let perChannel = AVAudioFormat.number(settings[AVEncoderBitRatePerChannelKey]).map { Int32($0) * channels }
        let bitRate = AVAudioFormat.number(settings[AVEncoderBitRateKey]).map { Int32($0) } ?? perChannel
            ?? Int32(32000 + quality * 800) * max(channels, 1) / 2 + 32000
        AMediaFormat_setInt32(f, AMEDIAFORMAT_KEY_BIT_RATE, bitRate)
        AMediaFormat_setInt32(f, AMEDIAFORMAT_KEY_MAX_INPUT_SIZE, 16384)
        guard AMediaCodec_configure(c, f, nil, nil, UInt32(AMEDIACODEC_CONFIGURE_FLAG_ENCODE)) == AMEDIA_OK,
              AMediaCodec_start(c) == AMEDIA_OK else {
            AMediaCodec_delete(c)
            return nil
        }
        if url.pathExtension.lowercased() == "aac" || url.pathExtension.lowercased() == "adts" {
            guard FileManager.default.createFile(atPath: url.path, contents: nil), let h = try? FileHandle(forWritingTo: url) else {
                AMediaCodec_stop(c); AMediaCodec_delete(c)
                return nil
            }
            adts = h
        } else {
            fd = open(url.path, O_CREAT | O_TRUNC | O_RDWR, 0o644)
            guard fd >= 0, let m = AMediaMuxer_new(fd, AMEDIAMUXER_OUTPUT_FORMAT_MPEG_4) else {
                AMediaCodec_stop(c); AMediaCodec_delete(c)
                return nil
            }
            muxer = m
        }
    }

    deinit {
        AMediaCodec_delete(codec)
        if let muxer { AMediaMuxer_delete(muxer) }
        if fd >= 0 { close(fd) }
        try? adts?.close()
    }

    func encode(interleavedInt16 data: Data, frames: Int) -> Bool {
        guard !failed else { return false }
        var offset = 0
        let bytesPerFrame = 2 * Int(channels)
        while offset < data.count {
            let index = AMediaCodec_dequeueInputBuffer(codec, 10_000)
            if index >= 0 {
                var capacity = 0
                guard let buffer = AMediaCodec_getInputBuffer(codec, Int(index), &capacity) else { return false }
                let n = min(capacity / bytesPerFrame * bytesPerFrame, data.count - offset)
                data.withUnsafeBytes { buffer.update(from: $0.baseAddress!.assumingMemoryBound(to: UInt8.self) + offset, count: n) }
                AMediaCodec_queueInputBuffer(codec, Int(index), 0, n, UInt64(presentationUs), 0)
                presentationUs += Int64(n / bytesPerFrame) * 1_000_000 / Int64(rate)
                offset += n
            }
            drain(waitUs: 0)
            if failed { return false }
        }
        return true
    }

    func finish() {
        var queued = false
        for _ in 0..<100 where !queued {
            let index = AMediaCodec_dequeueInputBuffer(codec, 10_000)
            if index >= 0 {
                AMediaCodec_queueInputBuffer(codec, Int(index), 0, 0, UInt64(presentationUs), UInt32(AMEDIACODEC_BUFFER_FLAG_END_OF_STREAM))
                queued = true
            }
            drain(waitUs: 0)
        }
        var done = false
        for _ in 0..<500 where !done { done = drain(waitUs: 10_000) }
        AMediaCodec_stop(codec)
        if let muxer, track >= 0 { AMediaMuxer_stop(muxer) }
    }

    /// Writes the encoder's ready packets; true once it has given the end of the stream.
    @discardableResult
    private func drain(waitUs: Int64) -> Bool {
        while true {
            var info = AMediaCodecBufferInfo()
            let index = AMediaCodec_dequeueOutputBuffer(codec, &info, waitUs)
            if index == Int(AMEDIACODEC_INFO_OUTPUT_FORMAT_CHANGED) {
                if let muxer, let f = AMediaCodec_getOutputFormat(codec) {
                    track = Int(AMediaMuxer_addTrack(muxer, f))
                    AMediaFormat_delete(f)
                    if track < 0 || AMediaMuxer_start(muxer) != AMEDIA_OK { failed = true }
                }
                continue
            }
            guard index >= 0 else { return false }
            let end = info.flags & UInt32(AMEDIACODEC_BUFFER_FLAG_END_OF_STREAM) != 0
            let config = info.flags & UInt32(AMEDIACODEC_BUFFER_FLAG_CODEC_CONFIG) != 0
            var capacity = 0
            if info.size > 0, !config, let buffer = AMediaCodec_getOutputBuffer(codec, Int(index), &capacity) {
                if let muxer, track >= 0 {
                    AMediaMuxer_writeSampleData(muxer, Int(track), buffer + Int(info.offset), &info)
                } else if let adts {
                    try? adts.write(contentsOf: adtsHeader(Int(info.size)) + Data(bytes: buffer + Int(info.offset), count: Int(info.size)))
                }
            }
            AMediaCodec_releaseOutputBuffer(codec, Int(index), false)
            if end { return true }
        }
    }

    private func adtsHeader(_ length: Int) -> Data {
        let rates: [Int32] = [96000, 88200, 64000, 48000, 44100, 32000, 24000, 22050, 16000, 12000, 11025, 8000, 7350]
        let index = rates.firstIndex(of: rate) ?? 4
        let full = length + 7
        let objectType = 1   // AAC LC: HE streams signal their extensions in the payload
        return Data([0xFF, 0xF1, UInt8(objectType << 6 | index << 2 | Int(channels) >> 2),
                     UInt8((Int(channels) & 3) << 6 | full >> 11), UInt8((full >> 3) & 0xFF), UInt8((full & 7) << 5 | 0x1F), 0xFC])
    }
}
#endif
