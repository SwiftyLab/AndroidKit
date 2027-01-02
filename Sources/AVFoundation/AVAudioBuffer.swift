// AVFAudio's buffers: linear PCM frames (one buffer per channel, or interleaved) and packets of encoded audio, in
// memory the buffer owns, described by an `AudioBufferList` as on iOS. Pure Swift.
import Foundation
#if canImport(Android)
import Android
#endif
import CoreMedia

/// A buffer of audio in a format.
open class AVAudioBuffer: NSObject, NSCopying, NSMutableCopying, @unchecked Sendable {
    public let format: AVAudioFormat
    let _list: UnsafeMutableAudioBufferListPointer

    init(format: AVAudioFormat, buffers: Int) {
        self.format = format
        _list = AudioBufferList.allocate(maximumBuffers: max(buffers, 1))
        super.init()
    }

    deinit { free(_list.unsafeMutablePointer) }

    open var audioBufferList: UnsafePointer<AudioBufferList> { _list.unsafePointer }
    open var mutableAudioBufferList: UnsafeMutablePointer<AudioBufferList> { _list.unsafeMutablePointer }

    open func copy(with zone: NSZone? = nil) -> Any { self }
    open func mutableCopy(with zone: NSZone? = nil) -> Any { self }
}

/// Frames of linear PCM.
open class AVAudioPCMBuffer: AVAudioBuffer, @unchecked Sendable {
    public let frameCapacity: AVAudioFrameCount
    /// Bytes per frame in one buffer.
    let _bytesPerFrame: Int
    private let _memory: UnsafeMutableRawPointer
    private let _owns: Bool
    private let _channelPointers: UnsafeMutablePointer<UnsafeMutableRawPointer>
    private let _deallocator: ((UnsafePointer<AudioBufferList>) -> Void)?
    private var _frameLength: AVAudioFrameCount = 0

    public convenience init?(pcmFormat format: AVAudioFormat, frameCapacity: AVAudioFrameCount) {
        guard format.streamDescription.pointee.mFormatID == kAudioFormatLinearPCM, format.streamDescription.pointee.mBytesPerFrame > 0 else {
            return nil
        }
        self.init(_format: format, frameCapacity: frameCapacity, memory: nil, deallocator: nil)
    }

    public convenience init?(PCMFormat format: AVAudioFormat, frameCapacity: AVAudioFrameCount) {
        self.init(pcmFormat: format, frameCapacity: frameCapacity)
    }

    /// A buffer over `bufferList`'s memory, which isn't copied; `deallocator` is called when the buffer goes.
    public convenience init?(pcmFormat format: AVAudioFormat, bufferListNoCopy bufferList: UnsafePointer<AudioBufferList>,
                             deallocator: ((UnsafePointer<AudioBufferList>) -> Void)? = nil) {
        let d = format.streamDescription.pointee
        let list = UnsafeMutableAudioBufferListPointer(UnsafeMutablePointer(mutating: bufferList))
        let expected = format.isInterleaved ? 1 : Int(d.mChannelsPerFrame)
        guard d.mFormatID == kAudioFormatLinearPCM, d.mBytesPerFrame > 0, list.count == expected,
              let first = list.first, first.mData != nil else { return nil }
        let frames = first.mDataByteSize / d.mBytesPerFrame
        self.init(_format: format, frameCapacity: frames, memory: list.map { $0.mData! }, deallocator: { _ in deallocator?(bufferList) })
        frameLength = frames
    }

    public convenience init?(PCMFormat format: AVAudioFormat, bufferListNoCopy bufferList: UnsafePointer<AudioBufferList>,
                             deallocator: ((UnsafePointer<AudioBufferList>) -> Void)? = nil) {
        self.init(pcmFormat: format, bufferListNoCopy: bufferList, deallocator: deallocator)
    }

    /// A copy of another buffer's frames, in a buffer of its frame length.
    public convenience init(copying source: AVAudioPCMBuffer) {
        self.init(_format: source.format, frameCapacity: max(source.frameLength, 1), memory: nil, deallocator: nil)
        frameLength = source.frameLength
        for i in 0..<source._list.count {
            if let from = source._list[i].mData, let to = _list[i].mData {
                to.copyMemory(from: from, byteCount: Int(source.frameLength) * source._bytesPerFrame)
            }
        }
    }

    init(_format format: AVAudioFormat, frameCapacity: AVAudioFrameCount, memory: [UnsafeMutableRawPointer]?,
         deallocator: ((UnsafePointer<AudioBufferList>) -> Void)?) {
        let d = format.streamDescription.pointee
        let buffers = format.isInterleaved ? 1 : Int(d.mChannelsPerFrame)
        self.frameCapacity = frameCapacity
        _bytesPerFrame = Int(d.mBytesPerFrame)
        let plane = Int(frameCapacity) * _bytesPerFrame
        _channelPointers = .allocate(capacity: buffers)
        if let memory {
            _memory = memory[0]
            _owns = false
            for i in 0..<buffers { (_channelPointers + i).initialize(to: memory[i]) }
        } else {
            let total = max(plane * buffers, 16)
            _memory = .allocate(byteCount: total, alignment: 16)
            _memory.initializeMemory(as: UInt8.self, repeating: 0, count: total)
            _owns = true
            for i in 0..<buffers { (_channelPointers + i).initialize(to: _memory + i * plane) }
        }
        _deallocator = deallocator
        super.init(format: format, buffers: buffers)
        for i in 0..<buffers {
            _list[i] = AudioBuffer(mNumberChannels: format.isInterleaved ? d.mChannelsPerFrame : 1, mDataByteSize: 0,
                                   mData: _channelPointers[i])
        }
    }

    deinit {
        _deallocator?(audioBufferList)
        if _owns { _memory.deallocate() }
        _channelPointers.deallocate()
    }

    /// The frames that hold audio; setting it sets the buffer list's byte sizes.
    open var frameLength: AVAudioFrameCount {
        get { _frameLength }
        set {
            precondition(newValue <= frameCapacity, "frameLength can't be more than frameCapacity")
            _frameLength = newValue
            for i in 0..<_list.count {
                var b = _list[i]
                b.mDataByteSize = newValue * UInt32(_bytesPerFrame)
                _list[i] = b
            }
        }
    }

    /// The distance between a channel's samples, in samples: the channel count when interleaved, else 1.
    open var stride: Int { format.isInterleaved ? Int(format.channelCount) : 1 }

    open var floatChannelData: UnsafePointer<UnsafeMutablePointer<Float>>? {
        format.commonFormat == .pcmFormatFloat32 ? UnsafePointer(UnsafeMutableRawPointer(_channelPointers).assumingMemoryBound(to: UnsafeMutablePointer<Float>.self)) : nil
    }

    open var int16ChannelData: UnsafePointer<UnsafeMutablePointer<Int16>>? {
        format.commonFormat == .pcmFormatInt16 ? UnsafePointer(UnsafeMutableRawPointer(_channelPointers).assumingMemoryBound(to: UnsafeMutablePointer<Int16>.self)) : nil
    }

    open var int32ChannelData: UnsafePointer<UnsafeMutablePointer<Int32>>? {
        format.commonFormat == .pcmFormatInt32 ? UnsafePointer(UnsafeMutableRawPointer(_channelPointers).assumingMemoryBound(to: UnsafeMutablePointer<Int32>.self)) : nil
    }

    /// Where buffer `i`'s bytes are.
    func _plane(_ i: Int) -> UnsafeMutableRawPointer { _channelPointers[i] }
    var _planes: Int { _list.count }

    public func withUnsafeAudioBufferList<R>(_ body: (UnsafePointer<AudioBufferList>) throws -> R) rethrows -> R {
        try body(audioBufferList)
    }

    open override func copy(with zone: NSZone? = nil) -> Any { AVAudioPCMBuffer(copying: self) }
    open override func mutableCopy(with zone: NSZone? = nil) -> Any { AVAudioPCMBuffer(copying: self) }
}

/// Packets of encoded audio, with their descriptions when the packets vary in size.
open class AVAudioCompressedBuffer: AVAudioBuffer, @unchecked Sendable {
    public let packetCapacity: AVAudioPacketCount
    public let maximumPacketSize: Int
    public let byteCapacity: UInt32
    public let data: UnsafeMutableRawPointer
    public let packetDescriptions: UnsafeMutablePointer<AudioStreamPacketDescription>?
    open var packetCount: AVAudioPacketCount = 0
    open var byteLength: UInt32 = 0 {
        didSet {
            var b = _list[0]
            b.mDataByteSize = byteLength
            _list[0] = b
        }
    }

    public init(format: AVAudioFormat, packetCapacity: AVAudioPacketCount, maximumPacketSize: Int) {
        self.packetCapacity = packetCapacity
        self.maximumPacketSize = maximumPacketSize
        byteCapacity = packetCapacity * UInt32(max(maximumPacketSize, 1))
        data = .allocate(byteCount: Int(max(byteCapacity, 16)), alignment: 16)
        packetDescriptions = .allocate(capacity: Int(max(packetCapacity, 1)))
        packetDescriptions?.initialize(repeating: AudioStreamPacketDescription(), count: Int(max(packetCapacity, 1)))
        super.init(format: format, buffers: 1)
        _list[0] = AudioBuffer(mNumberChannels: format.channelCount, mDataByteSize: 0, mData: data)
    }

    /// For a format whose packets are all one size (`mBytesPerPacket`).
    public convenience init(format: AVAudioFormat, packetCapacity: AVAudioPacketCount) {
        let size = Int(format.streamDescription.pointee.mBytesPerPacket)
        self.init(format: format, packetCapacity: packetCapacity, maximumPacketSize: size > 0 ? size : 1536 * Int(max(format.channelCount, 1)))
    }

    deinit {
        data.deallocate()
        packetDescriptions?.deallocate()
    }
}

extension AVAudioPCMBuffer {
    /// Converts `count` frames from `source` (at `from`) into this buffer (at `to`), changing the sample format and
    /// interleaving but not the rate; channels are matched by index, a missing one is silence.
    func _copyFrames(from source: AVAudioPCMBuffer, at from: Int, to: Int, count: Int) {
        guard count > 0 else { return }
        let channels = Int(format.channelCount), sourceChannels = Int(source.format.channelCount)
        for c in 0..<channels {
            if c >= sourceChannels {
                if sourceChannels == 1 {
                    _PCM.convert(source, channel: 0, from: from, into: self, channel: c, to: to, count: count)
                } else {
                    _PCM.fill(self, channel: c, to: to, count: count, value: 0)
                }
                continue
            }
            _PCM.convert(source, channel: c, from: from, into: self, channel: c, to: to, count: count)
        }
    }
}

/// Sample access in any of the PCM layouts, converting through Float.
enum _PCM {
    /// The address and step (in bytes) of channel `c` of a buffer.
    static func channel(_ b: AVAudioPCMBuffer, _ c: Int) -> (UnsafeMutableRawPointer, Int) {
        let bytes = b.format.commonFormat.bytesPerSample > 0 ? b.format.commonFormat.bytesPerSample : Int(b.format.streamDescription.pointee.mBitsPerChannel / 8)
        if b.format.isInterleaved { return (b._plane(0) + c * bytes, b._bytesPerFrame) }
        return (b._plane(c), bytes)
    }

    @inline(__always)
    static func read(_ p: UnsafeMutableRawPointer, _ format: AVAudioCommonFormat) -> Float {
        switch format {
        case .pcmFormatFloat32: return p.load(as: Float.self)
        case .pcmFormatFloat64: return Float(p.load(as: Double.self))
        case .pcmFormatInt16: return Float(p.loadUnaligned(as: Int16.self)) / 32768
        case .pcmFormatInt32: return Float(Double(p.loadUnaligned(as: Int32.self)) / 2147483648)
        case .otherFormat: return 0
        }
    }

    @inline(__always)
    static func write(_ v: Float, _ p: UnsafeMutableRawPointer, _ format: AVAudioCommonFormat) {
        switch format {
        case .pcmFormatFloat32: p.storeBytes(of: v, as: Float.self)
        case .pcmFormatFloat64: p.storeBytes(of: Double(v), as: Double.self)
        case .pcmFormatInt16: p.storeBytes(of: Int16(clamping: Int((max(-1, min(1, v)) * 32767).rounded())), as: Int16.self)
        case .pcmFormatInt32: p.storeBytes(of: Int32(clamping: Int64((Double(max(-1, min(1, v))) * 2147483647).rounded())), as: Int32.self)
        case .otherFormat: break
        }
    }

    static func convert(_ source: AVAudioPCMBuffer, channel sc: Int, from: Int, into dest: AVAudioPCMBuffer, channel dc: Int, to: Int, count: Int) {
        let (sp, ss) = channel(source, sc), (dp, ds) = channel(dest, dc)
        let sf = source.format.commonFormat, df = dest.format.commonFormat
        if sf == .pcmFormatFloat32, df == .pcmFormatFloat32, ss == 4, ds == 4 {
            (dp + to * 4).copyMemory(from: sp + from * 4, byteCount: count * 4)
            return
        }
        for i in 0..<count { write(read(sp + (from + i) * ss, sf), dp + (to + i) * ds, df) }
    }

    static func fill(_ dest: AVAudioPCMBuffer, channel c: Int, to: Int, count: Int, value: Float) {
        let (p, s) = channel(dest, c)
        let f = dest.format.commonFormat
        for i in 0..<count { write(value, p + (to + i) * s, f) }
    }

    /// Channel `c` of a standard (Float32, deinterleaved) buffer.
    static func floats(_ b: AVAudioPCMBuffer, _ c: Int) -> UnsafeMutablePointer<Float> {
        b._plane(c).assumingMemoryBound(to: Float.self)
    }
}
