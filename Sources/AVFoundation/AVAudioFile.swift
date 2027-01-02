// AVFAudio's audio files: linear PCM in WAVE, AIFF (and AIFF-C) and Core Audio Format files, read and written in
// Swift; other files (MP3, AAC in MP4 or ADTS, FLAC, Ogg) are decoded once by Android's codecs (AVAudioCodec.swift)
// into linear PCM that is then read the same way, and AAC files are written through Android's encoder. Reading
// converts to the processing format (Float32, one buffer per channel, unless asked otherwise); writing converts back.
import Foundation
#if canImport(Android)
import Android
#endif
import CoreMedia

/// The OSStatus codes the audio file functions use, as `NSOSStatusErrorDomain` errors.
enum _AudioFileError {
    static let unsupportedFileType: Int = 0x7479_703F      // 'typ?'
    static let unsupportedDataFormat: Int = 0x666D_743F    // 'fmt?'
    static let invalidFile: Int = 0x6474_613F              // 'dta?'
    static let permissions: Int = 0x7072_6D3F              // 'prm?'
    static let notOpen: Int = -38
    static let fileNotFound: Int = -43
    static let param: Int = -50

    static func error(_ code: Int) -> NSError { NSError(domain: NSOSStatusErrorDomain, code: code) }
}

/// The layout of a linear PCM file's samples.
struct _PCMContainer {
    enum Kind { case wave, aiff, caf }
    var kind: Kind
    var description: AudioStreamBasicDescription
    /// Where the sample data starts, and how many frames there are.
    var dataOffset: UInt64
    var frames: Int64

    var bytesPerFrame: Int { Int(description.mBytesPerFrame) }
    var bytesPerSample: Int { Int(description.mBitsPerChannel + 7) / 8 }
    var isFloat: Bool { description.mFormatFlags & kAudioFormatFlagIsFloat != 0 }
    var isBigEndian: Bool { description.mFormatFlags & kAudioFormatFlagIsBigEndian != 0 }
    var isSigned: Bool { description.mFormatFlags & kAudioFormatFlagIsSignedInteger != 0 }

    static func kind(for url: URL, settings: [String: Any]? = nil) -> Kind? {
        if let type = settings.flatMap({ AVAudioFormat.number($0[AVAudioFileTypeKey]) }).map({ UInt32($0) }) {
            switch type {
            case 0x5741_5645, 0x5257_3634, 0x5747_3634: return .wave   // 'WAVE', 'RF64', 'W64 '
            case 0x4149_4646, 0x4149_4643: return .aiff                 // 'AIFF', 'AIFC'
            case 0x6361_6666: return .caf                               // 'caff'
            default: break
            }
        }
        switch url.pathExtension.lowercased() {
        case "wav", "wave": return .wave
        case "aif", "aiff", "aifc": return .aiff
        case "caf": return .caf
        default: return nil
        }
    }

    // MARK: Reading headers

    static func read(_ handle: FileHandle) -> _PCMContainer? {
        guard (try? handle.seek(toOffset: 0)) != nil, let head = try? handle.read(upToCount: 12), head.count == 12 else { return nil }
        let tag = String(decoding: head[0..<4], as: UTF8.self)
        if tag == "RIFF", String(decoding: head[8..<12], as: UTF8.self) == "WAVE" { return readWave(handle) }
        if tag == "FORM" { return readAIFF(handle, type: String(decoding: head[8..<12], as: UTF8.self)) }
        if tag == "caff" { return readCAF(handle) }
        return nil
    }

    private static func readWave(_ handle: FileHandle) -> _PCMContainer? {
        var offset: UInt64 = 12
        var format: AudioStreamBasicDescription?
        while let header = try? { try handle.seek(toOffset: offset); return try handle.read(upToCount: 8) }(), header.count == 8 {
            let id = String(decoding: header[0..<4], as: UTF8.self)
            let size = UInt64(_le32(header, 4))
            if id == "fmt " {
                guard let body = try? handle.read(upToCount: Int(min(size, 64))), body.count >= 16 else { return nil }
                var tag = _le16(body, 0)
                let channels = UInt32(_le16(body, 2)), rate = Double(_le32(body, 4)), bits = UInt32(_le16(body, 14))
                if tag == 0xFFFE, body.count >= 26 { tag = _le16(body, 24) }       // WAVE_FORMAT_EXTENSIBLE's subformat
                guard (tag == 1 || tag == 3), channels > 0, bits > 0 else { return nil }
                let bytes = (bits + 7) / 8
                var flags: AudioFormatFlags = kAudioFormatFlagIsPacked
                if tag == 3 { flags |= kAudioFormatFlagIsFloat } else if bits > 8 { flags |= kAudioFormatFlagIsSignedInteger }
                format = AudioStreamBasicDescription(mSampleRate: rate, mFormatID: kAudioFormatLinearPCM, mFormatFlags: flags,
                                                     mBytesPerPacket: bytes * channels, mFramesPerPacket: 1,
                                                     mBytesPerFrame: bytes * channels, mChannelsPerFrame: channels,
                                                     mBitsPerChannel: bits, mReserved: 0)
            } else if id == "data", let format {
                let end = (try? handle.seekToEnd()) ?? 0
                let available = end > offset + 8 ? end - offset - 8 : 0
                let length = size == 0xFFFF_FFFF || size > available ? available : size
                return _PCMContainer(kind: .wave, description: format, dataOffset: offset + 8, frames: Int64(length) / Int64(format.mBytesPerFrame))
            }
            offset += 8 + size + (size & 1)
        }
        return nil
    }

    private static func readAIFF(_ handle: FileHandle, type: String) -> _PCMContainer? {
        guard type == "AIFF" || type == "AIFC" else { return nil }
        var offset: UInt64 = 12
        var format: AudioStreamBasicDescription?
        var frames: Int64 = 0
        while let header = try? { try handle.seek(toOffset: offset); return try handle.read(upToCount: 8) }(), header.count == 8 {
            let id = String(decoding: header[0..<4], as: UTF8.self)
            let size = UInt64(_be32(header, 4))
            if id == "COMM" {
                guard let body = try? handle.read(upToCount: Int(min(size, 64))), body.count >= 18 else { return nil }
                let channels = UInt32(_be16(body, 0)), bits = UInt32(_be16(body, 6))
                frames = Int64(_be32(body, 2))
                let rate = _extended(body, 8)
                var flags: AudioFormatFlags = kAudioFormatFlagIsPacked | kAudioFormatFlagIsBigEndian | kAudioFormatFlagIsSignedInteger
                if type == "AIFC", body.count >= 22 {
                    switch String(decoding: body[18..<22], as: UTF8.self) {
                    case "NONE", "twos": break
                    case "sowt": flags &= ~kAudioFormatFlagIsBigEndian
                    case "fl32", "FL32", "fl64", "FL64": flags = kAudioFormatFlagIsPacked | kAudioFormatFlagIsBigEndian | kAudioFormatFlagIsFloat
                    default: return nil
                    }
                }
                let bytes = (bits + 7) / 8
                format = AudioStreamBasicDescription(mSampleRate: rate, mFormatID: kAudioFormatLinearPCM, mFormatFlags: flags,
                                                     mBytesPerPacket: bytes * channels, mFramesPerPacket: 1, mBytesPerFrame: bytes * channels,
                                                     mChannelsPerFrame: channels, mBitsPerChannel: bits, mReserved: 0)
            } else if id == "SSND", let format {
                guard let body = try? handle.read(upToCount: 8), body.count == 8 else { return nil }
                let dataOffset = UInt64(_be32(body, 0))
                return _PCMContainer(kind: .aiff, description: format, dataOffset: offset + 16 + dataOffset, frames: frames)
            }
            offset += 8 + size + (size & 1)
        }
        return nil
    }

    private static func readCAF(_ handle: FileHandle) -> _PCMContainer? {
        var offset: UInt64 = 8
        var format: AudioStreamBasicDescription?
        while let header = try? { try handle.seek(toOffset: offset); return try handle.read(upToCount: 12) }(), header.count == 12 {
            let id = String(decoding: header[0..<4], as: UTF8.self)
            let size = Int64(bitPattern: _be64(header, 4))
            if id == "desc" {
                guard let b = try? handle.read(upToCount: 32), b.count == 32 else { return nil }
                let rate = Double(bitPattern: _be64(b, 0))
                let formatID = _be32(b, 8), flags = _be32(b, 12)
                guard formatID == kAudioFormatLinearPCM else { return nil }
                // CAF's linear PCM flags: bit 0 float, bit 1 little-endian.
                var f: AudioFormatFlags = kAudioFormatFlagIsPacked
                if flags & 1 != 0 { f |= kAudioFormatFlagIsFloat } else { f |= kAudioFormatFlagIsSignedInteger }
                if flags & 2 == 0 { f |= kAudioFormatFlagIsBigEndian }
                format = AudioStreamBasicDescription(mSampleRate: rate, mFormatID: formatID, mFormatFlags: f, mBytesPerPacket: _be32(b, 16),
                                                     mFramesPerPacket: _be32(b, 20), mBytesPerFrame: _be32(b, 16),
                                                     mChannelsPerFrame: _be32(b, 24), mBitsPerChannel: _be32(b, 28), mReserved: 0)
            } else if id == "data", let format, format.mBytesPerFrame > 0 {
                let start = offset + 12 + 4  // after the edit count
                let end = (try? handle.seekToEnd()) ?? start
                let length = size < 0 ? Int64(end - min(end, start)) : size - 4
                return _PCMContainer(kind: .caf, description: format, dataOffset: start, frames: max(length, 0) / Int64(format.mBytesPerFrame))
            }
            guard size >= 0 else { return nil }
            offset += 12 + UInt64(size)
        }
        return nil
    }

    // MARK: Writing headers

    /// The header for `frames` frames, written at the start of the file (and rewritten when the file closes).
    func header(frames: Int64) -> Data {
        let d = description
        let dataBytes = UInt64(frames) * UInt64(bytesPerFrame)
        var h = Data()
        switch kind {
        case .wave:
            let float = isFloat
            h.append(contentsOf: Array("RIFF".utf8)); h.append(_le(UInt32(truncatingIfNeeded: 36 + dataBytes)))
            h.append(contentsOf: Array("WAVEfmt ".utf8)); h.append(_le(UInt32(16)))
            h.append(_le(UInt16(float ? 3 : 1))); h.append(_le(UInt16(d.mChannelsPerFrame)))
            h.append(_le(UInt32(d.mSampleRate))); h.append(_le(UInt32(d.mSampleRate) * d.mBytesPerFrame))
            h.append(_le(UInt16(d.mBytesPerFrame))); h.append(_le(UInt16(d.mBitsPerChannel)))
            h.append(contentsOf: Array("data".utf8)); h.append(_le(UInt32(truncatingIfNeeded: dataBytes)))
        case .aiff:
            h.append(contentsOf: Array("FORM".utf8)); h.append(_be(UInt32(truncatingIfNeeded: 46 + dataBytes)))
            h.append(contentsOf: Array("AIFFCOMM".utf8)); h.append(_be(UInt32(18)))
            h.append(_be(UInt16(d.mChannelsPerFrame))); h.append(_be(UInt32(truncatingIfNeeded: frames)))
            h.append(_be(UInt16(d.mBitsPerChannel))); h.append(_extendedData(d.mSampleRate))
            h.append(contentsOf: Array("SSND".utf8)); h.append(_be(UInt32(truncatingIfNeeded: dataBytes + 8)))
            h.append(_be(UInt32(0))); h.append(_be(UInt32(0)))
        case .caf:
            h.append(contentsOf: Array("caff".utf8)); h.append(_be(UInt16(1))); h.append(_be(UInt16(0)))
            h.append(contentsOf: Array("desc".utf8)); h.append(_be(UInt64(32)))
            h.append(_be(d.mSampleRate.bitPattern)); h.append(_be(kAudioFormatLinearPCM))
            h.append(_be(UInt32((isFloat ? 1 : 0) | (isBigEndian ? 0 : 2))))
            h.append(_be(d.mBytesPerFrame)); h.append(_be(UInt32(1))); h.append(_be(d.mChannelsPerFrame)); h.append(_be(d.mBitsPerChannel))
            h.append(contentsOf: Array("data".utf8)); h.append(_be(UInt64(dataBytes + 4))); h.append(_be(UInt32(0)))
        }
        return h
    }

    // MARK: Samples

    /// Reads sample `c` of the frame at `p` as a Float.
    @inline(__always)
    func sample(_ p: UnsafeRawPointer, _ c: Int) -> Float {
        let q = p + c * bytesPerSample
        if isFloat {
            if bytesPerSample == 8 {
                let bits = q.loadUnaligned(as: UInt64.self)
                return Float(Double(bitPattern: isBigEndian ? UInt64(bigEndian: bits) : UInt64(littleEndian: bits)))
            }
            let bits = q.loadUnaligned(as: UInt32.self)
            return Float(bitPattern: isBigEndian ? UInt32(bigEndian: bits) : UInt32(littleEndian: bits))
        }
        var v: Int64 = 0
        for i in 0..<bytesPerSample {
            let byte = Int64(q.load(fromByteOffset: isBigEndian ? i : bytesPerSample - 1 - i, as: UInt8.self))
            v = v << 8 | byte
        }
        let bits = bytesPerSample * 8
        if bytesPerSample == 1 && !isSigned { return Float(v - 128) / 128 }
        if v & (1 << (bits - 1)) != 0 { v -= 1 << bits }
        return Float(Double(v) / Double(1 << (bits - 1)))
    }

    @inline(__always)
    func store(_ value: Float, _ p: UnsafeMutableRawPointer, _ c: Int) {
        let q = p + c * bytesPerSample
        let v = max(-1, min(1, value))
        if isFloat {
            if bytesPerSample == 8 {
                let bits = Double(v).bitPattern
                q.storeBytes(of: isBigEndian ? bits.bigEndian : bits.littleEndian, as: UInt64.self)
            } else {
                let bits = v.bitPattern
                q.storeBytes(of: isBigEndian ? bits.bigEndian : bits.littleEndian, as: UInt32.self)
            }
            return
        }
        let bits = bytesPerSample * 8
        var i: Int64
        if bytesPerSample == 1 && !isSigned {
            i = Int64((v * 127).rounded()) + 128
        } else {
            i = Int64((Double(v) * Double((Int64(1) << (bits - 1)) - 1)).rounded())
        }
        for b in 0..<bytesPerSample {
            let byte = UInt8(truncatingIfNeeded: i >> Int64(8 * b))
            q.storeBytes(of: byte, toByteOffset: isBigEndian ? bytesPerSample - 1 - b : b, as: UInt8.self)
        }
    }
}

// MARK: - The file

/// An audio file opened for reading or writing, a buffer of frames at a time.
open class AVAudioFile: NSObject, @unchecked Sendable {
    public let url: URL
    public let fileFormat: AVAudioFormat
    public let processingFormat: AVAudioFormat
    private let lock = NSRecursiveLock()
    private var handle: FileHandle?
    private var container: _PCMContainer
    private let writing: Bool
    private var _framePosition: AVAudioFramePosition = 0
    private var _length: AVAudioFramePosition
    /// Android's encoder, when an encoded file is being written; its PCM goes to `encoder` rather than the handle.
    private var encoder: _AudioEncoding?
    /// The decoded copy of an encoded file, deleted when the file closes.
    private var decodedCopy: URL?

    public convenience init(forReading fileURL: URL) throws {
        try self.init(forReading: fileURL, commonFormat: .pcmFormatFloat32, interleaved: false)
    }

    public init(forReading fileURL: URL, commonFormat format: AVAudioCommonFormat, interleaved: Bool) throws {
        url = fileURL
        writing = false
        guard FileManager.default.fileExists(atPath: fileURL.path) else { throw _AudioFileError.error(_AudioFileError.fileNotFound) }
        guard let h = try? FileHandle(forReadingFrom: fileURL) else { throw _AudioFileError.error(_AudioFileError.permissions) }
        var opened = h
        var found = _PCMContainer.read(h)
        var copy: URL?
        var encodedFormat: AVAudioFormat?
        if found == nil {
            // Not linear PCM in a container read here: decode it with the platform's codecs, if it has any.
            try? h.close()
            guard let decoded = _AudioCodec.decodeToPCM(fileURL) else { throw _AudioFileError.error(_AudioFileError.unsupportedFileType) }
            copy = decoded.pcmFile
            encodedFormat = decoded.sourceFormat
            guard let dh = try? FileHandle(forReadingFrom: decoded.pcmFile), let c = _PCMContainer.read(dh) else {
                try? FileManager.default.removeItem(at: decoded.pcmFile)
                throw _AudioFileError.error(_AudioFileError.invalidFile)
            }
            opened = dh
            found = c
        }
        guard let container = found, let fileFormat = encodedFormat ?? AVAudioFormat(streamDescription: [container.description]),
              let processing = AVAudioFormat(commonFormat: format == .otherFormat ? .pcmFormatFloat32 : format,
                                             sampleRate: container.description.mSampleRate,
                                             channels: container.description.mChannelsPerFrame, interleaved: interleaved) else {
            throw _AudioFileError.error(_AudioFileError.unsupportedDataFormat)
        }
        handle = opened
        decodedCopy = copy
        self.container = container
        self.fileFormat = fileFormat
        processingFormat = processing
        _length = container.frames
        super.init()
    }

    public convenience init(forWriting fileURL: URL, settings: [String: Any]) throws {
        try self.init(forWriting: fileURL, settings: settings, commonFormat: .pcmFormatFloat32, interleaved: false)
    }

    public init(forWriting fileURL: URL, settings: [String: Any], commonFormat format: AVAudioCommonFormat, interleaved: Bool) throws {
        url = fileURL
        writing = true
        guard let description = AVAudioFormat.description(settings: settings) else {
            throw _AudioFileError.error(_AudioFileError.unsupportedDataFormat)
        }
        let rate = description.mSampleRate, channels = description.mChannelsPerFrame
        guard let processing = AVAudioFormat(commonFormat: format == .otherFormat ? .pcmFormatFloat32 : format, sampleRate: rate,
                                             channels: channels, interleaved: interleaved) else {
            throw _AudioFileError.error(_AudioFileError.unsupportedDataFormat)
        }
        processingFormat = processing
        _length = 0
        if description.mFormatID == kAudioFormatLinearPCM {
            guard let kind = _PCMContainer.kind(for: fileURL, settings: settings) else { throw _AudioFileError.error(_AudioFileError.unsupportedFileType) }
            var d = description
            // The containers hold interleaved samples; AIFF is big-endian, WAVE little-endian.
            d.mFormatFlags &= ~kAudioFormatFlagIsNonInterleaved
            d.mBytesPerFrame = (d.mBitsPerChannel + 7) / 8 * channels
            d.mBytesPerPacket = d.mBytesPerFrame
            if kind == .aiff { d.mFormatFlags |= kAudioFormatFlagIsBigEndian; d.mFormatFlags &= ~kAudioFormatFlagIsFloat; d.mFormatFlags |= kAudioFormatFlagIsSignedInteger }
            if kind == .wave { d.mFormatFlags &= ~kAudioFormatFlagIsBigEndian }
            if d.mBitsPerChannel == 8, kind == .wave { d.mFormatFlags &= ~kAudioFormatFlagIsSignedInteger }
            container = _PCMContainer(kind: kind, description: d, dataOffset: 0, frames: 0)
            guard let ff = AVAudioFormat(streamDescription: [d]) else { throw _AudioFileError.error(_AudioFileError.unsupportedDataFormat) }
            fileFormat = ff
            guard FileManager.default.createFile(atPath: fileURL.path, contents: nil),
                  let h = try? FileHandle(forWritingTo: fileURL) else { throw _AudioFileError.error(_AudioFileError.permissions) }
            let header = container.header(frames: 0)
            try h.write(contentsOf: header)
            container.dataOffset = UInt64(header.count)
            handle = h
        } else {
            guard let ff = AVAudioFormat(streamDescription: [description]),
                  let enc = _AudioCodec.encoder(to: fileURL, settings: settings, format: description) else {
                throw _AudioFileError.error(_AudioFileError.unsupportedDataFormat)
            }
            fileFormat = ff
            encoder = enc
            container = _PCMContainer(kind: .wave, description: AVAudioFormat.pcmDescription(.pcmFormatInt16, sampleRate: rate, channels: channels, interleaved: true),
                                      dataOffset: 0, frames: 0)
        }
        super.init()
    }

    deinit { close() }

    /// Whether the file is open (until `close()`).
    open var isOpen: Bool { lock.withLock { handle != nil || encoder != nil } }

    /// Finishes writing (the header's sizes, or the encoder's last packets) and closes the file.
    open func close() {
        lock.withLock {
            if let encoder {
                encoder.finish()
                self.encoder = nil
            }
            guard let h = handle else { return }
            if writing {
                try? h.seek(toOffset: 0)
                try? h.write(contentsOf: container.header(frames: _length))
            }
            try? h.close()
            handle = nil
            if let decodedCopy { try? FileManager.default.removeItem(at: decodedCopy) }
        }
    }

    open var length: AVAudioFramePosition { lock.withLock { _length } }

    open var framePosition: AVAudioFramePosition {
        get { lock.withLock { _framePosition } }
        set { lock.withLock { _framePosition = max(0, newValue) } }
    }

    open func read(into buffer: AVAudioPCMBuffer) throws {
        try read(into: buffer, frameCount: buffer.frameCapacity)
    }

    /// Reads up to `frames` frames from `framePosition` into the buffer (which must be in the processing format's
    /// rate and channel count) and moves the position on.
    open func read(into buffer: AVAudioPCMBuffer, frameCount frames: AVAudioFrameCount) throws {
        try lock.withLock {
            guard !writing, let h = handle else { throw _AudioFileError.error(_AudioFileError.notOpen) }
            guard buffer.format.channelCount == processingFormat.channelCount, buffer.format.commonFormat != .otherFormat else {
                throw _AudioFileError.error(_AudioFileError.param)
            }
            let count = Int(min(Int64(min(frames, buffer.frameCapacity)), max(_length - _framePosition, 0)))
            buffer.frameLength = 0
            guard count > 0 else { return }
            try h.seek(toOffset: container.dataOffset + UInt64(_framePosition) * UInt64(container.bytesPerFrame))
            guard let data = try h.read(upToCount: count * container.bytesPerFrame) else { return }
            let got = data.count / container.bytesPerFrame
            let channels = Int(processingFormat.channelCount)
            let common = buffer.format.commonFormat
            data.withUnsafeBytes { raw in
                guard let base = raw.baseAddress else { return }
                for c in 0..<channels {
                    let (dest, step) = _PCM.channel(buffer, c)
                    for f in 0..<got {
                        _PCM.write(container.sample(base + f * container.bytesPerFrame, c), dest + f * step, common)
                    }
                }
            }
            buffer.frameLength = AVAudioFrameCount(got)
            _framePosition += AVAudioFramePosition(got)
        }
    }

    /// Writes the buffer's frames (in the processing format) at the end of the file.
    open func write(from buffer: AVAudioPCMBuffer) throws {
        try lock.withLock {
            guard writing, handle != nil || encoder != nil else { throw _AudioFileError.error(_AudioFileError.notOpen) }
            guard buffer.format.channelCount == processingFormat.channelCount, buffer.format.commonFormat != .otherFormat else {
                throw _AudioFileError.error(_AudioFileError.param)
            }
            let count = Int(buffer.frameLength)
            guard count > 0 else { return }
            var data = Data(count: count * container.bytesPerFrame)
            let channels = Int(processingFormat.channelCount)
            let common = buffer.format.commonFormat
            data.withUnsafeMutableBytes { raw in
                guard let base = raw.baseAddress else { return }
                for c in 0..<channels {
                    let (source, step) = _PCM.channel(buffer, c)
                    for f in 0..<count {
                        container.store(_PCM.read(source + f * step, common), base + f * container.bytesPerFrame, c)
                    }
                }
            }
            if let encoder {
                guard encoder.encode(interleavedInt16: data, frames: count) else { throw _AudioFileError.error(_AudioFileError.invalidFile) }
            } else if let h = handle {
                try h.seek(toOffset: container.dataOffset + UInt64(_length) * UInt64(container.bytesPerFrame))
                try h.write(contentsOf: data)
            }
            _length += AVAudioFramePosition(count)
            _framePosition = _length
        }
    }
}

// MARK: - Byte helpers

func _le16(_ d: Data, _ o: Int) -> UInt16 { UInt16(d[d.startIndex + o]) | UInt16(d[d.startIndex + o + 1]) << 8 }
func _le32(_ d: Data, _ o: Int) -> UInt32 { UInt32(_le16(d, o)) | UInt32(_le16(d, o + 2)) << 16 }
func _be16(_ d: Data, _ o: Int) -> UInt16 { UInt16(d[d.startIndex + o]) << 8 | UInt16(d[d.startIndex + o + 1]) }
func _be32(_ d: Data, _ o: Int) -> UInt32 { UInt32(_be16(d, o)) << 16 | UInt32(_be16(d, o + 2)) }
func _be64(_ d: Data, _ o: Int) -> UInt64 { UInt64(_be32(d, o)) << 32 | UInt64(_be32(d, o + 4)) }
func _le<T: FixedWidthInteger>(_ v: T) -> Data { withUnsafeBytes(of: v.littleEndian) { Data($0) } }
func _be<T: FixedWidthInteger>(_ v: T) -> Data { withUnsafeBytes(of: v.bigEndian) { Data($0) } }

/// An IEEE 754 80-bit extended number (AIFF's sample rate).
func _extended(_ d: Data, _ o: Int) -> Double {
    let exponent = Int(_be16(d, o) & 0x7FFF) - 16383
    let mantissa = _be64(d, o + 2)
    let sign: Double = _be16(d, o) & 0x8000 != 0 ? -1 : 1
    return sign * Double(mantissa) * pow(2, Double(exponent - 63))
}

func _extendedData(_ value: Double) -> Data {
    guard value > 0 else { return Data(count: 10) }
    var exponent = Int(floor(log2(value)))
    var mantissa = UInt64(value / pow(2, Double(exponent - 63)))
    if mantissa & (1 << 63) == 0 { mantissa <<= 1; exponent -= 1 }
    return _be(UInt16(exponent + 16383)) + _be(mantissa)
}
