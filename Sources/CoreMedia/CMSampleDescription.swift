// Format descriptions to and from the big-endian sample descriptions of QuickTime movies and ISO (MP4, 3GP)
// files, laid out as those file formats publish them: image, sound (versions 0, 1 and 2), text (3GPP timed
// text), time code, closed caption and boxed metadata descriptions, and the functions that swap a description's
// fixed fields between big-endian and host order. A description read back keeps its bytes in the "verbatim"
// extension. Pure Swift.
import Foundation

// MARK: - Bytes

/// Big-endian bytes being written.
private struct _Writer {
    var bytes: [UInt8] = []
    mutating func u8(_ v: UInt8) { bytes.append(v) }
    mutating func u16(_ v: UInt16) { bytes += [UInt8(v >> 8), UInt8(v & 0xff)] }
    mutating func u32(_ v: UInt32) { bytes += [UInt8(v >> 24), UInt8(v >> 16 & 0xff), UInt8(v >> 8 & 0xff), UInt8(v & 0xff)] }
    mutating func u64(_ v: UInt64) { u32(UInt32(v >> 32)); u32(UInt32(v & 0xffff_ffff)) }
    mutating func zeros(_ n: Int) { bytes += [UInt8](repeating: 0, count: n) }
    /// A box: its size, type and contents.
    mutating func box(_ type: UInt32, _ contents: [UInt8]) { u32(UInt32(8 + contents.count)); u32(type); bytes += contents }
    /// The sample description header: size (patched by `finish`), type, six reserved bytes and the data reference
    /// index, which CoreMedia leaves at 0xffff for the file writer to fill in.
    mutating func header(_ type: UInt32) { u32(0); u32(type); zeros(6); u16(0xffff) }
    func finish() -> [UInt8] {
        var b = bytes
        let n = UInt32(b.count)
        b[0] = UInt8(n >> 24); b[1] = UInt8(n >> 16 & 0xff); b[2] = UInt8(n >> 8 & 0xff); b[3] = UInt8(n & 0xff)
        return b
    }
}

/// Big-endian bytes being read; reads past the end give zero and mark it short.
private struct _Reader {
    let bytes: [UInt8]
    var at = 0
    var short = false
    init(_ bytes: [UInt8]) { self.bytes = bytes }
    var remaining: Int { max(bytes.count - at, 0) }
    mutating func u8() -> UInt8 {
        guard at < bytes.count else { short = true; return 0 }
        defer { at += 1 }
        return bytes[at]
    }
    mutating func u16() -> UInt16 { UInt16(u8()) << 8 | UInt16(u8()) }
    mutating func u32() -> UInt32 { UInt32(u16()) << 16 | UInt32(u16()) }
    mutating func u64() -> UInt64 { UInt64(u32()) << 32 | UInt64(u32()) }
    mutating func take(_ n: Int) -> [UInt8] {
        guard n >= 0, at + n <= bytes.count else { short = true; at = bytes.count; return [] }
        defer { at += n }
        return Array(bytes[at..<at + n])
    }
    /// The boxes from here to the end: each one's type and contents.
    mutating func boxes() -> [(type: UInt32, contents: [UInt8])]? {
        var out: [(UInt32, [UInt8])] = []
        while remaining >= 8 {
            let size = Int(u32()), type = u32()
            if size == 0 && type == 0 { break }
            guard size >= 8, size - 8 <= remaining else { return nil }
            out.append((type, take(size - 8)))
        }
        return out
    }
}

private func _bytes(_ buffer: CMBlockBuffer) -> [UInt8] {
    var out = [UInt8](repeating: 0, count: buffer._length)
    if !out.isEmpty {
        _ = out.withUnsafeMutableBytes { CMBlockBufferCopyDataBytes(buffer, atOffset: 0, dataLength: $0.count, destination: $0.baseAddress!) }
    }
    return out
}

private func _blockBuffer(_ bytes: [UInt8]) -> CMBlockBuffer {
    let b = CMBlockBuffer()
    let block = _MemoryBlock.owned(length: bytes.count, now: true)
    if !bytes.isEmpty { bytes.withUnsafeBytes { block.pointer!.copyMemory(from: $0.baseAddress!, byteCount: $0.count) } }
    b.pieces = [CMBlockBuffer.Piece(block: block, offset: 0, length: bytes.count)]
    return b
}

private func _deliver(_ bytes: [UInt8]?, _ status: OSStatus, _ out: UnsafeMutablePointer<CMBlockBuffer?>) -> OSStatus {
    guard status == _noErr, let bytes else { return status }
    out.pointee = _blockBuffer(bytes)
    return _noErr
}


private func _fourCCValue(_ value: Any?) -> UInt32? {
    if let s = (value as? String) ?? (value as? NSString).map({ String(describing: $0) }) {
        let b = Array(s.utf8)
        return b.count == 4 ? b.reduce(0) { $0 << 8 | UInt32($1) } : nil
    }
    return _number(value).map { UInt32(truncatingIfNeeded: Int64($0)) }
}

private let _verbatim = kCMFormatDescriptionExtension_VerbatimSampleDescription as String
private let _verbatimISO = kCMFormatDescriptionExtension_VerbatimISOSampleEntry as String

/// The flavour, checked against the ones a kind of description knows: nil (QuickTime) or one of `known`.
private func _isISO(_ flavor: CFString?, known: [CFString]) -> Bool? {
    guard let flavor else { return false }
    guard known.contains(flavor) else { return nil }
    return flavor != "QuickTimeMovie" && flavor != "QuickTimeMovieV2"
}

// MARK: - Image descriptions

private let _imageFlavors: [CFString] = ["QuickTimeMovie", "ISOFamily", "ISOFamilyWithAppleExtensions", "3GPFamily"]

private func _imageDescription(_ desc: CMFormatDescription, flavor: CFString?) -> ([UInt8]?, OSStatus) {
    guard desc._mediaType == kCMMediaType_Video, let dims = desc._dimensions else {
        return (nil, kCMFormatDescriptionBridgeError_InvalidFormatDescription)
    }
    guard let iso = _isISO(flavor, known: _imageFlavors) else { return (nil, kCMFormatDescriptionBridgeError_UnsupportedSampleDescriptionFlavor) }
    let ext = desc._extensions
    var type = desc._mediaSubType
    if iso && type == kCMVideoCodecType_JPEG { type = _fourCC("mjpg") }
    var w = _Writer()
    w.header(type)
    if iso {
        w.zeros(16)
    } else {
        w.u16(UInt16(truncatingIfNeeded: _int(ext[kCMFormatDescriptionExtension_Version as String]) ?? 0))
        w.u16(UInt16(truncatingIfNeeded: _int(ext[kCMFormatDescriptionExtension_RevisionLevel as String]) ?? 0))
        w.u32(_fourCCValue(ext[kCMFormatDescriptionExtension_Vendor as String]) ?? 0)
        w.u32(UInt32(truncatingIfNeeded: _int(ext[kCMFormatDescriptionExtension_TemporalQuality as String]) ?? 512))
        w.u32(UInt32(truncatingIfNeeded: _int(ext[kCMFormatDescriptionExtension_SpatialQuality as String]) ?? 512))
    }
    w.u16(UInt16(truncatingIfNeeded: dims.width))
    w.u16(UInt16(truncatingIfNeeded: dims.height))
    w.u32(0x0048_0000)
    w.u32(0x0048_0000)
    w.u32(0)
    w.u16(1)
    var name = [UInt8]()
    if !iso {
        let formatName = (ext[kCMFormatDescriptionExtension_FormatName as String] as? NSString).map { String(describing: $0) }
            ?? "'\(_fourCCString(type))'"
        name = Array(formatName.utf8.prefix(31))
    }
    if iso { w.zeros(32) } else { w.u8(UInt8(name.count)); w.bytes += name; w.zeros(31 - name.count) }
    w.u16(UInt16(truncatingIfNeeded: _int(ext[kCMFormatDescriptionExtension_Depth as String]) ?? 24))
    w.u16(0xffff)
    _writeAtoms(ext[kCMFormatDescriptionExtension_SampleDescriptionExtensionAtoms as String], into: &w)
    return (w.finish(), _noErr)
}

/// The extension atoms, sorted by type: a value is the atom's contents, or an array of them for repeated atoms.
private func _writeAtoms(_ value: Any?, into w: inout _Writer) {
    guard let atoms = value as? NSDictionary else { return }
    let sorted = atoms.compactMap { k, v -> (String, Any)? in
        guard let k = (k as? String) ?? (k as? NSString).map({ String(describing: $0) }) else { return nil }
        return (k, v)
    }.sorted { $0.0 < $1.0 }
    for (key, value) in sorted {
        let type = _fourCC(key)
        let items: [Any] = (value as? NSArray).map { $0.map { $0 } } ?? [value]
        for item in items {
            if let d = item as? NSData { w.box(type, [UInt8](Data(referencing: d))) } else if let d = item as? Data { w.box(type, [UInt8](d)) }
        }
    }
}

private func _readAtoms(_ r: inout _Reader) -> [String: Any]? {
    guard let boxes = r.boxes() else { return nil }
    var atoms: [String: [Data]] = [:]
    for (type, contents) in boxes { atoms[_fourCCString(type), default: []].append(Data(contents)) }
    return atoms.mapValues { $0.count == 1 ? $0[0] as Any : $0 as Any }
}

private func _fromImageDescription(_ bytes: [UInt8], flavor: CFString?) -> (CMFormatDescription?, OSStatus) {
    guard let iso = _isISO(flavor, known: _imageFlavors) else { return (nil, kCMFormatDescriptionBridgeError_UnsupportedSampleDescriptionFlavor) }
    var r = _Reader(bytes)
    let size = Int(r.u32()), type = r.u32()
    _ = r.take(6); _ = r.u16()
    let version = r.u16(), revision = r.u16(), vendor = r.u32(), temporal = r.u32(), spatial = r.u32()
    let width = r.u16(), height = r.u16()
    _ = r.u32(); _ = r.u32(); _ = r.u32(); _ = r.u16()
    let nameLength = Int(r.u8())
    let nameBytes = r.take(31)
    let depth = r.u16()
    _ = r.u16()
    guard !r.short, size >= 86, size <= bytes.count else { return (nil, kCMFormatDescriptionBridgeError_InvalidSerializedSampleDescription) }
    var tail = _Reader(Array(bytes[86..<size]))
    guard let atoms = _readAtoms(&tail) else { return (nil, kCMFormatDescriptionBridgeError_InvalidSerializedSampleDescription) }
    let name = String(decoding: nameBytes.prefix(min(nameLength, 31)), as: UTF8.self)
    var ext: [String: Any] = [
        kCMFormatDescriptionExtension_Depth as String: Int(Int16(bitPattern: depth)),
        kCMFormatDescriptionExtension_FormatName as String: name.isEmpty ? "'\(_fourCCString(type))'" : name,
        kCMFormatDescriptionExtension_RevisionLevel as String: Int(revision),
        kCMFormatDescriptionExtension_SpatialQuality as String: Int(spatial),
        kCMFormatDescriptionExtension_TemporalQuality as String: Int(temporal),
        kCMFormatDescriptionExtension_Version as String: Int(version),
        (iso ? _verbatimISO : _verbatim): Data(bytes[0..<size]),
    ]
    if vendor != 0 { ext[kCMFormatDescriptionExtension_Vendor as String] = _fourCCString(vendor) }
    if !atoms.isEmpty { ext[kCMFormatDescriptionExtension_SampleDescriptionExtensionAtoms as String] = atoms }
    return (CMFormatDescription(mediaType: kCMMediaType_Video, mediaSubType: type, extensions: ext,
                                dimensions: CMVideoDimensions(width: Int32(width), height: Int32(height))), _noErr)
}

public func CMVideoFormatDescriptionCopyAsBigEndianImageDescriptionBlockBuffer(
    allocator: CFAllocator?, videoFormatDescription: CMVideoFormatDescription, stringEncoding: CFStringEncoding,
    flavor: CMImageDescriptionFlavor?, blockBufferOut: UnsafeMutablePointer<CMBlockBuffer?>) -> OSStatus {
    let (bytes, status) = _imageDescription(videoFormatDescription, flavor: flavor?.rawValue)
    return _deliver(bytes, status, blockBufferOut)
}

public func CMVideoFormatDescriptionCreateFromBigEndianImageDescriptionData(
    allocator: CFAllocator?, bigEndianImageDescriptionData imageDescriptionData: UnsafePointer<UInt8>, size: Int,
    stringEncoding: CFStringEncoding, flavor: CMImageDescriptionFlavor?,
    formatDescriptionOut: UnsafeMutablePointer<CMVideoFormatDescription?>) -> OSStatus {
    let (desc, status) = _fromImageDescription(Array(UnsafeBufferPointer(start: imageDescriptionData, count: size)), flavor: flavor?.rawValue)
    if let desc { formatDescriptionOut.pointee = desc }
    return status
}

public func CMVideoFormatDescriptionCreateFromBigEndianImageDescriptionBlockBuffer(
    allocator: CFAllocator?, bigEndianImageDescriptionBlockBuffer imageDescriptionBlockBuffer: CMBlockBuffer,
    stringEncoding: CFStringEncoding, flavor: CMImageDescriptionFlavor?,
    formatDescriptionOut: UnsafeMutablePointer<CMVideoFormatDescription?>) -> OSStatus {
    let (desc, status) = _fromImageDescription(_bytes(imageDescriptionBlockBuffer), flavor: flavor?.rawValue)
    if let desc { formatDescriptionOut.pointee = desc }
    return status
}

// MARK: - Sound descriptions

private let _soundFlavors: [CFString] = ["QuickTimeMovie", "QuickTimeMovieV2", "ISOFamily", "3GPFamily"]

/// The sample entry types of linear PCM a version 0 or 1 sound description can carry.
private let _legacyPCMTypes: Set<UInt32> = ["sowt", "twos", "raw ", "fl32", "fl64", "in24", "in32"].reduce(into: []) { $0.insert(_fourCC($1)) }

/// The sample entry type of an audio format, which differs for AAC.
private func _soundEntryType(_ formatID: AudioFormatID) -> UInt32 { formatID == kAudioFormatMPEG4AAC ? _fourCC("mp4a") : formatID }
private func _formatID(entryType: UInt32) -> AudioFormatID { entryType == _fourCC("mp4a") ? kAudioFormatMPEG4AAC : entryType }

/// The legacy entry type for linear PCM, and whether it needs an 'enda' atom saying it's little-endian; nil when
/// only a version 2 description can describe it.
private func _legacyPCM(_ d: AudioStreamBasicDescription) -> (type: UInt32, littleEndian: Bool)? {
    let f = d.mFormatFlags
    guard f & kAudioFormatFlagIsNonInterleaved == 0, d.mFramesPerPacket == 1, d.mChannelsPerFrame > 0,
          d.mBytesPerFrame == d.mBitsPerChannel / 8 * d.mChannelsPerFrame else { return nil }
    let big = f & kAudioFormatFlagIsBigEndian != 0
    if f & kAudioFormatFlagIsFloat != 0 {
        switch d.mBitsPerChannel {
        case 32: return (_fourCC("fl32"), !big)
        case 64: return (_fourCC("fl64"), !big)
        default: return nil
        }
    }
    let signed = f & kAudioFormatFlagIsSignedInteger != 0
    switch (d.mBitsPerChannel, signed) {
    case (8, false): return (_fourCC("raw "), false)
    case (8, true): return (_fourCC("twos"), false)
    case (16, true): return (big ? _fourCC("twos") : _fourCC("sowt"), false)
    case (24, true): return (_fourCC("in24"), !big)
    case (32, true): return (_fourCC("in32"), !big)
    default: return nil
    }
}

private func _soundDescription(_ desc: CMFormatDescription, flavor: CFString?) -> ([UInt8]?, OSStatus) {
    guard let audio = desc._audio else { return (nil, kCMFormatDescriptionBridgeError_InvalidFormatDescription) }
    guard let iso = _isISO(flavor, known: _soundFlavors) else { return (nil, kCMFormatDescriptionBridgeError_UnsupportedSampleDescriptionFlavor) }
    let d = audio.streamDescription
    let pcm = d.mFormatID == kAudioFormatLinearPCM
    let cookie = audio.magicCookie.map { [UInt8]($0) }
    var w = _Writer()
    if iso {
        // ISO sample entries carry encoded audio only; the sample rate is 16.16 fixed point.
        guard !pcm else { return (nil, -2030) }
        w.header(_soundEntryType(d.mFormatID))
        w.zeros(8)
        w.u16(UInt16(truncatingIfNeeded: d.mChannelsPerFrame))
        w.u16(16)
        w.zeros(4)
        w.u32(d.mSampleRate < 65536 ? UInt32(d.mSampleRate) << 16 : 0)
        if let cookie { _writeCookie(cookie, formatID: d.mFormatID, into: &w) }
        return (w.finish(), _noErr)
    }
    let legacy = pcm ? _legacyPCM(d) : nil
    if flavor == "QuickTimeMovieV2" || (pcm && legacy == nil) || d.mSampleRate >= 65536 {
        w.header(pcm ? _fourCC("lpcm") : _soundEntryType(d.mFormatID))
        w.u16(2); w.u16(0); w.u32(0)
        w.u16(3); w.u16(16); w.u16(0xfffe); w.u16(0); w.u32(0x0001_0000)
        w.u32(72)
        w.u64(d.mSampleRate.bitPattern)
        w.u32(d.mChannelsPerFrame)
        w.u32(0x7f00_0000)
        w.u32(d.mBitsPerChannel)
        w.u32(pcm ? d.mFormatFlags : 0)
        w.u32(d.mBytesPerPacket)
        w.u32(d.mFramesPerPacket)
        if let cookie { w.box(_fourCC("wave"), _waveContents(entryType: _soundEntryType(d.mFormatID), littleEndian: nil, cookie: cookie)) }
        return (w.finish(), _noErr)
    }
    let type = legacy?.type ?? _soundEntryType(d.mFormatID)
    w.header(type)
    w.u16(1); w.u16(0); w.u32(0)
    w.u16(UInt16(truncatingIfNeeded: d.mChannelsPerFrame))
    w.u16(16)
    w.u16(pcm ? 0xffff : 0xfffe)
    w.u16(0)
    w.u32(UInt32(d.mSampleRate) << 16)
    if pcm {
        let channels = max(d.mChannelsPerFrame, 1)
        w.u32(1); w.u32(d.mBytesPerFrame / channels); w.u32(d.mBytesPerFrame); w.u32(2)
    } else {
        w.u32(d.mFramesPerPacket); w.u32(1); w.u32(d.mChannelsPerFrame); w.u32(2)
    }
    if legacy?.littleEndian == true || cookie != nil {
        w.box(_fourCC("wave"), _waveContents(entryType: type, littleEndian: legacy?.littleEndian == true ? true : nil, cookie: cookie))
    }
    return (w.finish(), _noErr)
}

/// A QuickTime 'wave' atom's contents: the format, whether it's little-endian, the magic cookie and a terminator.
private func _waveContents(entryType: UInt32, littleEndian: Bool?, cookie: [UInt8]?) -> [UInt8] {
    var w = _Writer()
    var frma = _Writer(); frma.u32(entryType)
    w.box(_fourCC("frma"), frma.bytes)
    if littleEndian == true { w.box(_fourCC("enda"), [0, 1]) }
    if let cookie { w.bytes += cookie }
    w.u32(8); w.u32(0)
    return w.bytes
}

/// An ISO entry's magic cookie: AAC's as an 'esds' box, others as the atoms they already are.
private func _writeCookie(_ cookie: [UInt8], formatID: AudioFormatID, into w: inout _Writer) {
    if formatID == kAudioFormatMPEG4AAC { w.box(_fourCC("esds"), [0, 0, 0, 0] + cookie) } else { w.bytes += cookie }
}

private func _fromSoundDescription(_ bytes: [UInt8], flavor: CFString?) -> (CMFormatDescription?, OSStatus) {
    guard let iso = _isISO(flavor, known: _soundFlavors) else { return (nil, kCMFormatDescriptionBridgeError_UnsupportedSampleDescriptionFlavor) }
    var r = _Reader(bytes)
    let size = Int(r.u32()), type = r.u32()
    _ = r.take(6); _ = r.u16()
    let version = r.u16()
    _ = r.u16(); _ = r.u32()
    guard size <= bytes.count, size >= 36 else { return (nil, kCMFormatDescriptionBridgeError_InvalidSerializedSampleDescription) }
    var d = AudioStreamBasicDescription()
    var littleEndian = false
    var cookie: [UInt8]?
    func readWave(_ contents: [UInt8]) -> Bool {
        var wr = _Reader(contents)
        guard let boxes = wr.boxes() else { return false }
        var rest = _Writer()
        for (t, c) in boxes {
            if t == 0 && c.isEmpty { break } // End of the wave atom, outside the codec cookie.
            if t == _fourCC("frma") { continue }
            if t == _fourCC("enda") { littleEndian = c.last == 1; continue }
            rest.box(t, c)
        }
        if !rest.bytes.isEmpty { cookie = rest.bytes }
        return true
    }
    if version == 2 && !iso {
        _ = r.take(12)
        _ = r.u32()
        let rate = Double(bitPattern: r.u64())
        let channels = r.u32()
        _ = r.u32()
        let bits = r.u32(), flags = r.u32(), bytesPerPacket = r.u32(), framesPerPacket = r.u32()
        guard !r.short, size >= 72 else { return (nil, kCMFormatDescriptionBridgeError_InvalidSerializedSampleDescription) }
        let pcm = type == _fourCC("lpcm")
        d = AudioStreamBasicDescription(mSampleRate: rate, mFormatID: pcm ? kAudioFormatLinearPCM : _formatID(entryType: type),
                                        mFormatFlags: pcm ? flags : 0, mBytesPerPacket: bytesPerPacket, mFramesPerPacket: framesPerPacket,
                                        mBytesPerFrame: pcm && framesPerPacket > 0 ? bytesPerPacket / framesPerPacket : 0,
                                        mChannelsPerFrame: channels, mBitsPerChannel: bits, mReserved: 0)
        var tail = _Reader(Array(bytes[72..<size]))
        guard let boxes = tail.boxes() else { return (nil, kCMFormatDescriptionBridgeError_InvalidSerializedSampleDescription) }
        for (t, c) in boxes where t == _fourCC("wave") { guard readWave(c) else { return (nil, kCMFormatDescriptionBridgeError_InvalidSerializedSampleDescription) } }
    } else {
        let channels = UInt32(r.u16()), sampleSize = UInt32(r.u16())
        _ = r.u16(); _ = r.u16()
        let rate = Double(r.u32() >> 16)
        var framesPerPacket: UInt32 = 0
        var end = 36
        if version == 1 && !iso {
            framesPerPacket = r.u32(); _ = r.u32(); _ = r.u32(); _ = r.u32()
            end = 52
        }
        guard !r.short, size >= end else { return (nil, kCMFormatDescriptionBridgeError_InvalidSerializedSampleDescription) }
        var tail = _Reader(Array(bytes[end..<size]))
        guard let boxes = tail.boxes() else { return (nil, kCMFormatDescriptionBridgeError_InvalidSerializedSampleDescription) }
        for (t, c) in boxes {
            if t == _fourCC("wave") {
                guard readWave(c) else { return (nil, kCMFormatDescriptionBridgeError_InvalidSerializedSampleDescription) }
            } else if t == _fourCC("esds") {
                cookie = Array(c.dropFirst(4))
            } else {
                var b = _Writer(); b.box(t, c); cookie = (cookie ?? []) + b.bytes
            }
        }
        if _legacyPCMTypes.contains(type) {
            var flags: AudioFormatFlags = kAudioFormatFlagIsPacked
            var bits = sampleSize
            switch _fourCCString(type) {
            case "sowt": flags |= kAudioFormatFlagIsSignedInteger; bits = 16
            case "twos": flags |= kAudioFormatFlagIsSignedInteger | kAudioFormatFlagIsBigEndian
            case "raw ": bits = 8
            case "fl32": flags |= kAudioFormatFlagIsFloat; bits = 32
            case "fl64": flags |= kAudioFormatFlagIsFloat; bits = 64
            case "in24": flags |= kAudioFormatFlagIsSignedInteger; bits = 24
            default: flags |= kAudioFormatFlagIsSignedInteger; bits = 32
            }
            if bits > 8 && !littleEndian && type != _fourCC("sowt") { flags |= kAudioFormatFlagIsBigEndian }
            if type == _fourCC("twos") && bits == 8 { flags &= ~kAudioFormatFlagIsBigEndian }
            let bytesPerFrame = bits / 8 * channels
            d = AudioStreamBasicDescription(mSampleRate: rate, mFormatID: kAudioFormatLinearPCM, mFormatFlags: flags,
                                            mBytesPerPacket: bytesPerFrame, mFramesPerPacket: 1, mBytesPerFrame: bytesPerFrame,
                                            mChannelsPerFrame: channels, mBitsPerChannel: bits, mReserved: 0)
        } else {
            let formatID = _formatID(entryType: type)
            d = AudioStreamBasicDescription(mSampleRate: rate, mFormatID: formatID, mFormatFlags: 0, mBytesPerPacket: 0,
                                            mFramesPerPacket: framesPerPacket == 0 && formatID == kAudioFormatMPEG4AAC ? 1024 : framesPerPacket,
                                            mBytesPerFrame: 0, mChannelsPerFrame: channels, mBitsPerChannel: 0, mReserved: 0)
        }
    }
    let parts = _AudioParts(streamDescription: d, layout: nil, magicCookie: cookie.map { Data($0) })
    return (CMFormatDescription(mediaType: kCMMediaType_Audio, mediaSubType: d.mFormatID,
                                extensions: [iso ? _verbatimISO : _verbatim: Data(bytes[0..<size])], audio: parts), _noErr)
}

public func CMAudioFormatDescriptionCopyAsBigEndianSoundDescriptionBlockBuffer(
    allocator: CFAllocator?, audioFormatDescription: CMAudioFormatDescription, flavor: CMSoundDescriptionFlavor?,
    blockBufferOut: UnsafeMutablePointer<CMBlockBuffer?>) -> OSStatus {
    let (bytes, status) = _soundDescription(audioFormatDescription, flavor: flavor?.rawValue)
    return _deliver(bytes, status, blockBufferOut)
}

public func CMAudioFormatDescriptionCreateFromBigEndianSoundDescriptionData(
    allocator: CFAllocator?, bigEndianSoundDescriptionData soundDescriptionData: UnsafePointer<UInt8>, size: Int,
    flavor: CMSoundDescriptionFlavor?, formatDescriptionOut: UnsafeMutablePointer<CMAudioFormatDescription?>) -> OSStatus {
    let (desc, status) = _fromSoundDescription(Array(UnsafeBufferPointer(start: soundDescriptionData, count: size)), flavor: flavor?.rawValue)
    if let desc { formatDescriptionOut.pointee = desc }
    return status
}

public func CMAudioFormatDescriptionCreateFromBigEndianSoundDescriptionBlockBuffer(
    allocator: CFAllocator?, bigEndianSoundDescriptionBlockBuffer soundDescriptionBlockBuffer: CMBlockBuffer,
    flavor: CMSoundDescriptionFlavor?, formatDescriptionOut: UnsafeMutablePointer<CMAudioFormatDescription?>) -> OSStatus {
    let (desc, status) = _fromSoundDescription(_bytes(soundDescriptionBlockBuffer), flavor: flavor?.rawValue)
    if let desc { formatDescriptionOut.pointee = desc }
    return status
}

/// Whether the description is a version 0 or 1 QuickTime one of linear PCM, whose sample tables count bytes the
/// old constant-bit-rate way.
public func CMDoesBigEndianSoundDescriptionRequireLegacyCBRSampleTableLayout(_ soundDescriptionBlockBuffer: CMBlockBuffer,
                                                                            flavor: CMSoundDescriptionFlavor?) -> Bool {
    guard _isISO(flavor?.rawValue, known: _soundFlavors) == false else { return false }
    var r = _Reader(_bytes(soundDescriptionBlockBuffer))
    _ = r.u32()
    let type = r.u32()
    _ = r.take(8)
    let version = r.u16()
    return !r.short && version < 2 && _legacyPCMTypes.contains(type)
}

// MARK: - Time code descriptions

private func _timeCodeDescription(_ desc: CMFormatDescription, flavor: CFString?) -> ([UInt8]?, OSStatus) {
    guard desc._mediaType == kCMMediaType_TimeCode, let tc = desc._timeCode else {
        return (nil, kCMFormatDescriptionBridgeError_InvalidFormatDescription)
    }
    guard _isISO(flavor, known: _imageFlavors) != nil else { return (nil, kCMFormatDescriptionBridgeError_UnsupportedSampleDescriptionFlavor) }
    var w = _Writer()
    w.header(desc._mediaSubType)
    w.u32(0)
    w.u32(tc.flags)
    w.u32(UInt32(bitPattern: tc.frameDuration.timescale))
    w.u32(UInt32(truncatingIfNeeded: tc.frameDuration.value))
    w.u8(UInt8(truncatingIfNeeded: tc.frameQuanta))
    w.u8(0)
    return (w.finish(), _noErr)
}

private func _fromTimeCodeDescription(_ bytes: [UInt8], flavor: CFString?) -> (CMFormatDescription?, OSStatus) {
    guard _isISO(flavor, known: _imageFlavors) != nil else { return (nil, kCMFormatDescriptionBridgeError_UnsupportedSampleDescriptionFlavor) }
    var r = _Reader(bytes)
    let size = Int(r.u32()), type = r.u32()
    _ = r.take(6); _ = r.u16(); _ = r.u32()
    let flags = r.u32(), timescale = r.u32(), duration = r.u32(), quanta = r.u8()
    guard !r.short, size >= 34, size <= bytes.count, timescale > 0 else {
        return (nil, kCMFormatDescriptionBridgeError_InvalidSerializedSampleDescription)
    }
    return (CMFormatDescription(mediaType: kCMMediaType_TimeCode, mediaSubType: type, extensions: [_verbatim: Data(bytes[0..<size])],
                                timeCode: (CMTime(value: CMTimeValue(duration), timescale: CMTimeScale(bitPattern: timescale)),
                                           UInt32(quanta), flags)), _noErr)
}

public func CMTimeCodeFormatDescriptionCopyAsBigEndianTimeCodeDescriptionBlockBuffer(
    allocator: CFAllocator?, timeCodeFormatDescription: CMTimeCodeFormatDescription, flavor: CMTimeCodeDescriptionFlavor?,
    blockBufferOut: UnsafeMutablePointer<CMBlockBuffer?>) -> OSStatus {
    let (bytes, status) = _timeCodeDescription(timeCodeFormatDescription, flavor: flavor?.rawValue)
    return _deliver(bytes, status, blockBufferOut)
}

public func CMTimeCodeFormatDescriptionCreateFromBigEndianTimeCodeDescriptionData(
    allocator: CFAllocator?, bigEndianTimeCodeDescriptionData timeCodeDescriptionData: UnsafePointer<UInt8>, size: Int,
    flavor: CMTimeCodeDescriptionFlavor?, formatDescriptionOut: UnsafeMutablePointer<CMTimeCodeFormatDescription?>) -> OSStatus {
    let (desc, status) = _fromTimeCodeDescription(Array(UnsafeBufferPointer(start: timeCodeDescriptionData, count: size)), flavor: flavor?.rawValue)
    if let desc { formatDescriptionOut.pointee = desc }
    return status
}

public func CMTimeCodeFormatDescriptionCreateFromBigEndianTimeCodeDescriptionBlockBuffer(
    allocator: CFAllocator?, bigEndianTimeCodeDescriptionBlockBuffer timeCodeDescriptionBlockBuffer: CMBlockBuffer,
    flavor: CMTimeCodeDescriptionFlavor?, formatDescriptionOut: UnsafeMutablePointer<CMTimeCodeFormatDescription?>) -> OSStatus {
    let (desc, status) = _fromTimeCodeDescription(_bytes(timeCodeDescriptionBlockBuffer), flavor: flavor?.rawValue)
    if let desc { formatDescriptionOut.pointee = desc }
    return status
}

// MARK: - Closed caption descriptions

private func _closedCaptionDescription(_ desc: CMFormatDescription, flavor: CFString?) -> ([UInt8]?, OSStatus) {
    guard desc._mediaType == kCMMediaType_ClosedCaption else { return (nil, kCMFormatDescriptionBridgeError_InvalidFormatDescription) }
    guard _isISO(flavor, known: _imageFlavors) != nil else { return (nil, kCMFormatDescriptionBridgeError_UnsupportedSampleDescriptionFlavor) }
    var w = _Writer()
    w.header(desc._mediaSubType)
    _writeAtoms(desc._extensions[kCMFormatDescriptionExtension_SampleDescriptionExtensionAtoms as String], into: &w)
    return (w.finish(), _noErr)
}

private func _fromClosedCaptionDescription(_ bytes: [UInt8], flavor: CFString?) -> (CMFormatDescription?, OSStatus) {
    guard _isISO(flavor, known: _imageFlavors) != nil else { return (nil, kCMFormatDescriptionBridgeError_UnsupportedSampleDescriptionFlavor) }
    var r = _Reader(bytes)
    let size = Int(r.u32()), type = r.u32()
    guard !r.short, size >= 16, size <= bytes.count else { return (nil, kCMFormatDescriptionBridgeError_InvalidSerializedSampleDescription) }
    var tail = _Reader(Array(bytes[16..<size]))
    guard let atoms = _readAtoms(&tail) else { return (nil, kCMFormatDescriptionBridgeError_InvalidSerializedSampleDescription) }
    var ext: [String: Any] = [_verbatim: Data(bytes[0..<size])]
    if !atoms.isEmpty { ext[kCMFormatDescriptionExtension_SampleDescriptionExtensionAtoms as String] = atoms }
    return (CMFormatDescription(mediaType: kCMMediaType_ClosedCaption, mediaSubType: type, extensions: ext), _noErr)
}

public func CMClosedCaptionFormatDescriptionCopyAsBigEndianClosedCaptionDescriptionBlockBuffer(
    allocator: CFAllocator?, closedCaptionFormatDescription: CMClosedCaptionFormatDescription, flavor: CMClosedCaptionDescriptionFlavor?,
    blockBufferOut: UnsafeMutablePointer<CMBlockBuffer?>) -> OSStatus {
    let (bytes, status) = _closedCaptionDescription(closedCaptionFormatDescription, flavor: flavor?.rawValue)
    return _deliver(bytes, status, blockBufferOut)
}

public func CMClosedCaptionFormatDescriptionCreateFromBigEndianClosedCaptionDescriptionData(
    allocator: CFAllocator?, bigEndianClosedCaptionDescriptionData closedCaptionDescriptionData: UnsafePointer<UInt8>, size: Int,
    flavor: CMClosedCaptionDescriptionFlavor?, formatDescriptionOut: UnsafeMutablePointer<CMClosedCaptionFormatDescription?>) -> OSStatus {
    let (desc, status) = _fromClosedCaptionDescription(Array(UnsafeBufferPointer(start: closedCaptionDescriptionData, count: size)),
                                                       flavor: flavor?.rawValue)
    if let desc { formatDescriptionOut.pointee = desc }
    return status
}

public func CMClosedCaptionFormatDescriptionCreateFromBigEndianClosedCaptionDescriptionBlockBuffer(
    allocator: CFAllocator?, bigEndianClosedCaptionDescriptionBlockBuffer closedCaptionDescriptionBlockBuffer: CMBlockBuffer,
    flavor: CMClosedCaptionDescriptionFlavor?, formatDescriptionOut: UnsafeMutablePointer<CMClosedCaptionFormatDescription?>) -> OSStatus {
    let (desc, status) = _fromClosedCaptionDescription(_bytes(closedCaptionDescriptionBlockBuffer), flavor: flavor?.rawValue)
    if let desc { formatDescriptionOut.pointee = desc }
    return status
}

// MARK: - Text descriptions (3GPP timed text)

private func _dict(_ value: Any?) -> [String: Any] {
    if let d = value as? NSDictionary {
        var out: [String: Any] = [:]
        for (k, v) in d { if let k = (k as? String) ?? (k as? NSString).map({ String(describing: $0) }) { out[k] = v } }
        return out
    }
    return (value as? [String: Any]) ?? [:]
}

private func _textDescription(_ desc: CMFormatDescription, flavor: CFString?) -> ([UInt8]?, OSStatus) {
    guard desc._mediaType == kCMMediaType_Text || desc._mediaType == kCMMediaType_Subtitle else {
        return (nil, kCMFormatDescriptionBridgeError_InvalidFormatDescription)
    }
    guard _isISO(flavor, known: _imageFlavors) != nil else { return (nil, kCMFormatDescriptionBridgeError_UnsupportedSampleDescriptionFlavor) }
    // QuickTime text descriptions aren't written; only 3GPP timed text is.
    guard desc._mediaSubType == kCMTextFormatType_3GText else { return (nil, kCMFormatDescriptionBridgeError_InvalidParameter) }
    let ext = desc._extensions
    func color(_ value: Any?, into w: inout _Writer) {
        let c = _dict(value)
        for k in [kCMTextFormatDescriptionColor_Red, kCMTextFormatDescriptionColor_Green, kCMTextFormatDescriptionColor_Blue,
                  kCMTextFormatDescriptionColor_Alpha] {
            w.u8(UInt8(truncatingIfNeeded: _int(c[k as String]) ?? 0))
        }
    }
    var w = _Writer()
    w.header(desc._mediaSubType)
    w.u32(UInt32(truncatingIfNeeded: _int(ext[kCMTextFormatDescriptionExtension_DisplayFlags as String]) ?? 0))
    w.u8(UInt8(truncatingIfNeeded: _int(ext[kCMTextFormatDescriptionExtension_HorizontalJustification as String]) ?? 0))
    w.u8(UInt8(truncatingIfNeeded: _int(ext[kCMTextFormatDescriptionExtension_VerticalJustification as String]) ?? 0))
    color(ext[kCMTextFormatDescriptionExtension_BackgroundColor as String], into: &w)
    let box = _dict(ext[kCMTextFormatDescriptionExtension_DefaultTextBox as String])
    for k in [kCMTextFormatDescriptionRect_Top, kCMTextFormatDescriptionRect_Left, kCMTextFormatDescriptionRect_Bottom,
              kCMTextFormatDescriptionRect_Right] {
        w.u16(UInt16(truncatingIfNeeded: _int(box[k as String]) ?? 0))
    }
    let style = _dict(ext[kCMTextFormatDescriptionExtension_DefaultStyle as String])
    w.u16(UInt16(truncatingIfNeeded: _int(style[kCMTextFormatDescriptionStyle_StartChar as String]) ?? 0))
    w.u16(UInt16(truncatingIfNeeded: _int(style[kCMTextFormatDescriptionStyle_EndChar as String]) ?? 0))
    w.u16(UInt16(truncatingIfNeeded: _int(style[kCMTextFormatDescriptionStyle_Font as String]) ?? 0))
    w.u8(UInt8(truncatingIfNeeded: _int(style[kCMTextFormatDescriptionStyle_FontFace as String]) ?? 0))
    w.u8(UInt8(truncatingIfNeeded: _int(style[kCMTextFormatDescriptionStyle_FontSize as String]) ?? 0))
    color(style[kCMTextFormatDescriptionStyle_ForegroundColor as String], into: &w)
    let fonts = _dict(ext[kCMTextFormatDescriptionExtension_FontTable as String])
        .compactMap { k, v -> (UInt16, [UInt8])? in
            guard let id = UInt16(k), let name = (v as? String) ?? (v as? NSString).map({ String(describing: $0) }) else { return nil }
            return (id, Array(name.utf8.prefix(255)))
        }
        .sorted { $0.0 < $1.0 }
    var ftab = _Writer()
    ftab.u16(UInt16(fonts.count))
    for (id, name) in fonts { ftab.u16(id); ftab.u8(UInt8(name.count)); ftab.bytes += name }
    w.box(_fourCC("ftab"), ftab.bytes)
    return (w.finish(), _noErr)
}

private func _fromTextDescription(_ bytes: [UInt8], flavor: CFString?, mediaType: CMMediaType) -> (CMFormatDescription?, OSStatus) {
    guard _isISO(flavor, known: _imageFlavors) != nil else { return (nil, kCMFormatDescriptionBridgeError_UnsupportedSampleDescriptionFlavor) }
    var r = _Reader(bytes)
    let size = Int(r.u32()), type = r.u32()
    _ = r.take(6); _ = r.u16()
    guard type == kCMTextFormatType_3GText else { return (nil, kCMFormatDescriptionBridgeError_InvalidSerializedSampleDescription) }
    // The values come back signed, as the 8- and 16-bit fields are read on iOS.
    func s8() -> Int { Int(Int8(bitPattern: r.u8())) }
    func s16() -> Int { Int(Int16(bitPattern: r.u16())) }
    func color() -> [String: Any] {
        [kCMTextFormatDescriptionColor_Red as String: s8(), kCMTextFormatDescriptionColor_Green as String: s8(),
         kCMTextFormatDescriptionColor_Blue as String: s8(), kCMTextFormatDescriptionColor_Alpha as String: s8()]
    }
    let flags = r.u32()
    let horizontal = s8(), vertical = s8()
    let background = color()
    let top = s16(), left = s16(), bottom = s16(), right = s16()
    let start = Int(r.u16()), end = Int(r.u16()), font = Int(r.u16()), face = Int(r.u8()), fontSize = Int(r.u8())
    let foreground = color()
    guard !r.short, size >= 46, size <= bytes.count else { return (nil, kCMFormatDescriptionBridgeError_InvalidSerializedSampleDescription) }
    var tail = _Reader(Array(bytes[46..<size]))
    guard let boxes = tail.boxes() else { return (nil, kCMFormatDescriptionBridgeError_InvalidSerializedSampleDescription) }
    var fonts: [String: String] = [:]
    for (t, c) in boxes where t == _fourCC("ftab") {
        var fr = _Reader(c)
        let count = Int(fr.u16())
        for _ in 0..<count {
            let id = fr.u16(), length = Int(fr.u8())
            fonts[String(id)] = String(decoding: fr.take(length), as: UTF8.self)
        }
        guard !fr.short else { return (nil, kCMFormatDescriptionBridgeError_InvalidSerializedSampleDescription) }
    }
    var ext: [String: Any] = [
        kCMTextFormatDescriptionExtension_DisplayFlags as String: Int(flags),
        kCMTextFormatDescriptionExtension_HorizontalJustification as String: horizontal,
        kCMTextFormatDescriptionExtension_VerticalJustification as String: vertical,
        kCMTextFormatDescriptionExtension_BackgroundColor as String: background,
        kCMTextFormatDescriptionExtension_DefaultTextBox as String: [
            kCMTextFormatDescriptionRect_Top as String: top, kCMTextFormatDescriptionRect_Left as String: left,
            kCMTextFormatDescriptionRect_Bottom as String: bottom, kCMTextFormatDescriptionRect_Right as String: right,
        ],
        kCMTextFormatDescriptionExtension_DefaultStyle as String: [
            kCMTextFormatDescriptionStyle_StartChar as String: start, kCMTextFormatDescriptionStyle_EndChar as String: end,
            kCMTextFormatDescriptionStyle_Font as String: font, kCMTextFormatDescriptionStyle_FontFace as String: face,
            kCMTextFormatDescriptionStyle_FontSize as String: fontSize,
            kCMTextFormatDescriptionStyle_ForegroundColor as String: foreground,
        ] as [String: Any],
    ]
    if !fonts.isEmpty { ext[kCMTextFormatDescriptionExtension_FontTable as String] = fonts }
    return (CMFormatDescription(mediaType: mediaType, mediaSubType: type, extensions: ext), _noErr)
}

public func CMTextFormatDescriptionCopyAsBigEndianTextDescriptionBlockBuffer(
    allocator: CFAllocator?, textFormatDescription: CMTextFormatDescription, flavor: CMTextDescriptionFlavor?,
    blockBufferOut: UnsafeMutablePointer<CMBlockBuffer?>) -> OSStatus {
    let (bytes, status) = _textDescription(textFormatDescription, flavor: flavor?.rawValue)
    return _deliver(bytes, status, blockBufferOut)
}

public func CMTextFormatDescriptionCreateFromBigEndianTextDescriptionData(
    allocator: CFAllocator?, bigEndianTextDescriptionData textDescriptionData: UnsafePointer<UInt8>, size: Int,
    flavor: CMTextDescriptionFlavor?, mediaType: CMMediaType,
    formatDescriptionOut: UnsafeMutablePointer<CMTextFormatDescription?>) -> OSStatus {
    let (desc, status) = _fromTextDescription(Array(UnsafeBufferPointer(start: textDescriptionData, count: size)),
                                              flavor: flavor?.rawValue, mediaType: mediaType)
    if let desc { formatDescriptionOut.pointee = desc }
    return status
}

public func CMTextFormatDescriptionCreateFromBigEndianTextDescriptionBlockBuffer(
    allocator: CFAllocator?, bigEndianTextDescriptionBlockBuffer textDescriptionBlockBuffer: CMBlockBuffer,
    flavor: CMTextDescriptionFlavor?, mediaType: CMMediaType,
    formatDescriptionOut: UnsafeMutablePointer<CMTextFormatDescription?>) -> OSStatus {
    let (desc, status) = _fromTextDescription(_bytes(textDescriptionBlockBuffer), flavor: flavor?.rawValue, mediaType: mediaType)
    if let desc { formatDescriptionOut.pointee = desc }
    return status
}

// MARK: - Metadata descriptions (boxed)

private func _data(_ value: Any?) -> [UInt8]? {
    if let d = value as? NSData { return [UInt8](Data(referencing: d)) }
    if let d = value as? Data { return [UInt8](d) }
    return nil
}

private func _metadataDescription(_ desc: CMFormatDescription, flavor: CFString?) -> ([UInt8]?, OSStatus) {
    guard desc._mediaType == kCMMediaType_Metadata, desc._mediaSubType == kCMMetadataFormatType_Boxed else {
        return (nil, kCMFormatDescriptionBridgeError_InvalidFormatDescription)
    }
    guard _isISO(flavor, known: _imageFlavors) != nil else { return (nil, kCMFormatDescriptionBridgeError_UnsupportedSampleDescriptionFlavor) }
    var keys = _Writer()
    for (id, entry) in desc._metadataKeys {
        var key = _Writer()
        var keyd = _Writer()
        keyd.u32(UInt32(truncatingIfNeeded: Int64(_number(entry[kCMMetadataFormatDescriptionKey_Namespace as String]) ?? 0)))
        keyd.bytes += _data(entry[kCMMetadataFormatDescriptionKey_Value as String]) ?? []
        key.box(_fourCC("keyd"), keyd.bytes)
        if let type = _data(entry[kCMMetadataFormatDescriptionKey_DataType as String]) {
            var dtyp = _Writer()
            dtyp.u32(UInt32(truncatingIfNeeded: Int64(_number(entry[kCMMetadataFormatDescriptionKey_DataTypeNamespace as String]) ?? 0)))
            dtyp.bytes += type
            key.box(_fourCC("dtyp"), dtyp.bytes)
        }
        if let tag = (entry[kCMMetadataFormatDescriptionKey_LanguageTag as String] as? NSString).map({ String(describing: $0) })
            ?? (entry[kCMMetadataFormatDescriptionKey_LanguageTag as String] as? String) {
            key.box(_fourCC("loca"), Array(tag.utf8) + [0])
        }
        keys.box(id, key.bytes)
    }
    var w = _Writer()
    w.header(kCMMetadataFormatType_Boxed)
    w.box(_fourCC("keys"), keys.bytes)
    return (w.finish(), _noErr)
}

private func _fromMetadataDescription(_ bytes: [UInt8], flavor: CFString?) -> (CMFormatDescription?, OSStatus) {
    guard _isISO(flavor, known: _imageFlavors) != nil else { return (nil, kCMFormatDescriptionBridgeError_UnsupportedSampleDescriptionFlavor) }
    var r = _Reader(bytes)
    let size = Int(r.u32()), type = r.u32()
    guard !r.short, size >= 16, size <= bytes.count else { return (nil, kCMFormatDescriptionBridgeError_InvalidSerializedSampleDescription) }
    guard type == kCMMetadataFormatType_Boxed else { return (nil, kCMFormatDescriptionBridgeError_UnsupportedSampleDescriptionFlavor) }
    var tail = _Reader(Array(bytes[16..<size]))
    guard let boxes = tail.boxes() else { return (nil, kCMFormatDescriptionBridgeError_InvalidSerializedSampleDescription) }
    var entries: [(UInt32, [String: Any])] = []
    for (t, c) in boxes where t == _fourCC("keys") {
        var kr = _Reader(c)
        guard let keys = kr.boxes() else { return (nil, kCMFormatDescriptionBridgeError_InvalidSerializedSampleDescription) }
        for (id, contents) in keys {
            var er = _Reader(contents)
            guard let parts = er.boxes() else { return (nil, kCMFormatDescriptionBridgeError_InvalidSerializedSampleDescription) }
            var entry: [String: Any] = [:]
            for (pt, pc) in parts {
                var pr = _Reader(pc)
                switch _fourCCString(pt) {
                case "keyd":
                    entry[kCMMetadataFormatDescriptionKey_Namespace as String] = Int(pr.u32())
                    entry[kCMMetadataFormatDescriptionKey_Value as String] = Data(pr.take(pr.remaining))
                case "dtyp":
                    entry[kCMMetadataFormatDescriptionKey_DataTypeNamespace as String] = Int(pr.u32())
                    entry[kCMMetadataFormatDescriptionKey_DataType as String] = Data(pr.take(pr.remaining))
                case "loca":
                    entry[kCMMetadataFormatDescriptionKey_LanguageTag as String] =
                        String(decoding: pc.prefix { $0 != 0 }, as: UTF8.self)
                default:
                    break
                }
            }
            entries.append((id, entry))
        }
    }
    return (CMFormatDescription(_metadataType: type, keys: entries), _noErr)
}

public func CMMetadataFormatDescriptionCopyAsBigEndianMetadataDescriptionBlockBuffer(
    allocator: CFAllocator?, metadataFormatDescription: CMMetadataFormatDescription, flavor: CMMetadataDescriptionFlavor?,
    blockBufferOut: UnsafeMutablePointer<CMBlockBuffer?>) -> OSStatus {
    let (bytes, status) = _metadataDescription(metadataFormatDescription, flavor: flavor?.rawValue)
    return _deliver(bytes, status, blockBufferOut)
}

public func CMMetadataFormatDescriptionCreateFromBigEndianMetadataDescriptionData(
    allocator: CFAllocator?, bigEndianMetadataDescriptionData metadataDescriptionData: UnsafePointer<UInt8>, size: Int,
    flavor: CMMetadataDescriptionFlavor?, formatDescriptionOut: UnsafeMutablePointer<CMMetadataFormatDescription?>) -> OSStatus {
    let (desc, status) = _fromMetadataDescription(Array(UnsafeBufferPointer(start: metadataDescriptionData, count: size)),
                                                  flavor: flavor?.rawValue)
    if let desc { formatDescriptionOut.pointee = desc }
    return status
}

public func CMMetadataFormatDescriptionCreateFromBigEndianMetadataDescriptionBlockBuffer(
    allocator: CFAllocator?, bigEndianMetadataDescriptionBlockBuffer metadataDescriptionBlockBuffer: CMBlockBuffer,
    flavor: CMMetadataDescriptionFlavor?, formatDescriptionOut: UnsafeMutablePointer<CMMetadataFormatDescription?>) -> OSStatus {
    let (desc, status) = _fromMetadataDescription(_bytes(metadataDescriptionBlockBuffer), flavor: flavor?.rawValue)
    if let desc { formatDescriptionOut.pointee = desc }
    return status
}

// MARK: - Swapping

/// Swaps the fields of the given widths, one after another from the start, between big-endian and host order.
/// Widths of 1 and negative widths (runs of bytes) are left as they are. Returns false when the data is too short.
private func _swap(_ p: UnsafeMutablePointer<UInt8>, _ size: Int, _ widths: [Int], from start: Int = 0) -> Bool {
    var at = start
    for width in widths {
        let n = abs(width)
        guard at + n <= size else { return false }
        if width > 1 {
            var i = at, j = at + width - 1
            while i < j { (p[i], p[j]) = (p[j], p[i]); i += 1; j -= 1 }
        }
        at += n
    }
    return true
}

/// Whether host order differs from big-endian, so that there's anything to swap.
private let _hostIsLittleEndian = 1.littleEndian == 1

/// The sample description header: size, type, six reserved bytes and the data reference index.
private let _headerWidths = [4, 4, -6, 2]

private func _read16(_ p: UnsafeMutablePointer<UInt8>, at offset: Int, bigEndian: Bool) -> UInt16 {
    let v = UInt16(p[offset]) << 8 | UInt16(p[offset + 1])
    return bigEndian || !_hostIsLittleEndian ? v : v.byteSwapped
}

private func _swapImage(_ p: UnsafeMutablePointer<UInt8>, _ size: Int) -> OSStatus {
    guard _hostIsLittleEndian else { return size >= 86 ? _noErr : kCMFormatDescriptionBridgeError_InvalidParameter }
    return _swap(p, size, _headerWidths + [2, 2, 4, 4, 4, 2, 2, 4, 4, 4, 2, -32, 2, 2]) ? _noErr : kCMFormatDescriptionBridgeError_InvalidParameter
}

private func _swapSound(_ p: UnsafeMutablePointer<UInt8>, _ size: Int, fromBigEndian: Bool) -> OSStatus {
    guard size >= 36 else { return kCMFormatDescriptionBridgeError_InvalidParameter }
    guard _hostIsLittleEndian else { return _noErr }
    let version = _read16(p, at: 16, bigEndian: fromBigEndian)
    var widths = _headerWidths + [2, 2, 4]
    switch version {
    case 2: widths += [2, 2, 2, 2, 4, 4, 8, 4, 4, 4, 4, 4, 4]
    case 1: widths += [2, 2, 2, 2, 4, 4, 4, 4, 4]
    default: widths += [2, 2, 2, 2, 4]
    }
    return _swap(p, size, widths) ? _noErr : kCMFormatDescriptionBridgeError_InvalidParameter
}

private func _swapTimeCode(_ p: UnsafeMutablePointer<UInt8>, _ size: Int) -> OSStatus {
    guard size >= 34 else { return kCMFormatDescriptionBridgeError_InvalidParameter }
    guard _hostIsLittleEndian else { return _noErr }
    return _swap(p, size, _headerWidths + [4, 4, 4, 4, 1, 1]) ? _noErr : kCMFormatDescriptionBridgeError_InvalidParameter
}

private func _swapHeaderOnly(_ p: UnsafeMutablePointer<UInt8>, _ size: Int) -> OSStatus {
    guard size >= 16 else { return kCMFormatDescriptionBridgeError_InvalidParameter }
    guard _hostIsLittleEndian else { return _noErr }
    return _swap(p, size, _headerWidths) ? _noErr : kCMFormatDescriptionBridgeError_InvalidParameter
}

private func _swapText(_ p: UnsafeMutablePointer<UInt8>, _ size: Int, fromBigEndian: Bool) -> OSStatus {
    guard size >= 16 else { return kCMFormatDescriptionBridgeError_InvalidParameter }
    guard _hostIsLittleEndian else { return _noErr }
    // The type tells the layouts apart: it reads 'tx3g' or 'text' in the order the data is in now.
    let raw = UInt32(p[4]) << 24 | UInt32(p[5]) << 16 | UInt32(p[6]) << 8 | UInt32(p[7])
    let type = fromBigEndian ? raw : raw.byteSwapped
    let widths: [Int]
    if type == kCMTextFormatType_3GText {
        // Flags, justifications, background colour, text box, then the default style record.
        widths = _headerWidths + [4, 1, 1, -4, 2, 2, 2, 2, 2, 2, 2, 1, 1, -4]
    } else if type == kCMTextFormatType_QTText {
        // Flags, justification, background colour, text box, reserved, font, face, reserved, foreground colour.
        widths = _headerWidths + [4, 4, 2, 2, 2, 2, 2, 2, 2, -8, 2, 2, 1, 2, 2, 2, 2]
    } else {
        return kCMFormatDescriptionBridgeError_InvalidParameter
    }
    return _swap(p, size, widths) ? _noErr : kCMFormatDescriptionBridgeError_InvalidParameter
}

@discardableResult
public func CMSwapBigEndianImageDescriptionToHost(_ imageDescriptionData: UnsafeMutablePointer<UInt8>, _ imageDescriptionSize: Int) -> OSStatus {
    _swapImage(imageDescriptionData, imageDescriptionSize)
}

@discardableResult
public func CMSwapHostEndianImageDescriptionToBig(_ imageDescriptionData: UnsafeMutablePointer<UInt8>, _ imageDescriptionSize: Int) -> OSStatus {
    _swapImage(imageDescriptionData, imageDescriptionSize)
}

@discardableResult
public func CMSwapBigEndianSoundDescriptionToHost(_ soundDescriptionData: UnsafeMutablePointer<UInt8>, _ soundDescriptionSize: Int) -> OSStatus {
    _swapSound(soundDescriptionData, soundDescriptionSize, fromBigEndian: true)
}

@discardableResult
public func CMSwapHostEndianSoundDescriptionToBig(_ soundDescriptionData: UnsafeMutablePointer<UInt8>, _ soundDescriptionSize: Int) -> OSStatus {
    _swapSound(soundDescriptionData, soundDescriptionSize, fromBigEndian: false)
}

@discardableResult
public func CMSwapBigEndianTextDescriptionToHost(_ textDescriptionData: UnsafeMutablePointer<UInt8>, _ textDescriptionSize: Int) -> OSStatus {
    _swapText(textDescriptionData, textDescriptionSize, fromBigEndian: true)
}

@discardableResult
public func CMSwapHostEndianTextDescriptionToBig(_ textDescriptionData: UnsafeMutablePointer<UInt8>, _ textDescriptionSize: Int) -> OSStatus {
    _swapText(textDescriptionData, textDescriptionSize, fromBigEndian: false)
}

@discardableResult
public func CMSwapBigEndianTimeCodeDescriptionToHost(_ timeCodeDescriptionData: UnsafeMutablePointer<UInt8>,
                                                     _ timeCodeDescriptionSize: Int) -> OSStatus {
    _swapTimeCode(timeCodeDescriptionData, timeCodeDescriptionSize)
}

@discardableResult
public func CMSwapHostEndianTimeCodeDescriptionToBig(_ timeCodeDescriptionData: UnsafeMutablePointer<UInt8>,
                                                     _ timeCodeDescriptionSize: Int) -> OSStatus {
    _swapTimeCode(timeCodeDescriptionData, timeCodeDescriptionSize)
}

@discardableResult
public func CMSwapBigEndianClosedCaptionDescriptionToHost(_ closedCaptionDescriptionData: UnsafeMutablePointer<UInt8>,
                                                          _ closedCaptionDescriptionSize: Int) -> OSStatus {
    _swapHeaderOnly(closedCaptionDescriptionData, closedCaptionDescriptionSize)
}

@discardableResult
public func CMSwapHostEndianClosedCaptionDescriptionToBig(_ closedCaptionDescriptionData: UnsafeMutablePointer<UInt8>,
                                                          _ closedCaptionDescriptionSize: Int) -> OSStatus {
    _swapHeaderOnly(closedCaptionDescriptionData, closedCaptionDescriptionSize)
}

@discardableResult
public func CMSwapBigEndianMetadataDescriptionToHost(_ metadataDescriptionData: UnsafeMutablePointer<UInt8>,
                                                     _ metadataDescriptionSize: Int) -> OSStatus {
    _swapHeaderOnly(metadataDescriptionData, metadataDescriptionSize)
}

@discardableResult
public func CMSwapHostEndianMetadataDescriptionToBig(_ metadataDescriptionData: UnsafeMutablePointer<UInt8>,
                                                     _ metadataDescriptionSize: Int) -> OSStatus {
    _swapHeaderOnly(metadataDescriptionData, metadataDescriptionSize)
}
