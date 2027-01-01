import Foundation
import CoreGraphics
import CoreMedia

// Reads what AVAsset reports from an ISO base media file (MP4, M4A, M4V, MOV, 3GP) in Swift: the movie and track
// headers, each track's sample tables and the metadata (QuickTime `mdta`, iTunes `ilst`, QuickTime and ISO user
// data). Only the `moov` box is read, so a large file costs a few small reads.

enum _MP4Reader {
    /// The movie's description, or nil when the file isn't an ISO base media file.
    static func read(url: URL) -> _AssetInfo? {
        guard let handle = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? handle.close() }
        guard let moov = findMoov(handle) else { return nil }
        var info = parseMoov(moov)
        info?.isLocal = true
        return info
    }

    /// Parses a `moov` box's payload (for tests and in-memory data).
    static func read(data: Data) -> _AssetInfo? {
        var reader = _Bytes(data)
        while let box = reader.nextBox() {
            if box.type == "moov" { return parseMoov(box.payload) }
        }
        return nil
    }

    private static func findMoov(_ handle: FileHandle) -> Data? { findMoovAndBrand(handle)?.moov }

    /// The `moov` box's payload and the `ftyp` box's major brand ("qt  " for QuickTime movies; empty without one).
    static func findMoovAndBrand(_ handle: FileHandle) -> (moov: Data, brand: String)? {
        var brand = ""
        var offset: UInt64 = 0
        while true {
            guard (try? handle.seek(toOffset: offset)) != nil, let head = try? handle.read(upToCount: 16), head.count >= 8 else { return nil }
            let size32 = head.withUnsafeBytes { UInt32(bigEndian: $0.loadUnaligned(as: UInt32.self)) }
            let type = String(bytes: head[4..<8], encoding: .isoLatin1) ?? ""
            var size = UInt64(size32), header: UInt64 = 8
            if size32 == 1 {
                guard head.count >= 16 else { return nil }
                size = head.withUnsafeBytes { UInt64(bigEndian: $0.loadUnaligned(fromByteOffset: 8, as: UInt64.self)) }
                header = 16
            } else if size32 == 0 {
                size = (try? handle.seekToEnd()).map { $0 - offset } ?? 0
            }
            guard size >= header else { return nil }
            if offset == 0 {
                // The first box of an ISO file is `ftyp` (or, in old QuickTime files, one of these).
                guard ["ftyp", "moov", "mdat", "wide", "free", "skip", "pnot"].contains(type) else { return nil }
            }
            if type == "ftyp", head.count >= 12 { brand = String(bytes: head[8..<12], encoding: .isoLatin1) ?? "" }
            if type == "moov" {
                guard size - header < 64 << 20, (try? handle.seek(toOffset: offset + header)) != nil,
                      let payload = try? handle.read(upToCount: Int(size - header)) else { return nil }
                return (payload, brand)
            }
            offset += size
        }
    }

    // MARK: Boxes

    static func parseMoov(_ moov: Data) -> _AssetInfo? {
        var info = _AssetInfo()
        var reader = _Bytes(moov)
        var movieTimescale: Int32 = 600
        while let box = reader.nextBox() {
            switch box.type {
            case "mvhd":
                var b = _Bytes(box.payload)
                let version = b.u8(); b.skip(3)
                let created: UInt64
                let scale: UInt32
                let duration: UInt64
                if version == 1 {
                    created = b.u64(); b.skip(8); scale = b.u32(); duration = b.u64()
                } else {
                    created = UInt64(b.u32()); b.skip(4); scale = b.u32(); duration = UInt64(b.u32())
                }
                movieTimescale = Int32(clamping: scale == 0 ? 600 : scale)
                info.duration = duration == UInt64(UInt32.max) || duration == .max ? .indefinite
                    : CMTime(value: Int64(clamping: duration), timescale: movieTimescale)
                info.preferredRate = Float(b.fixed32())
                info.preferredVolume = Float(b.fixed16())
                b.skip(10)
                info.preferredTransform = b.matrix()
                if created > 0 { info.creationDate = Date(timeIntervalSince1970: Double(created) - 2_082_844_800) }
            case "trak":
                if let track = parseTrak(box.payload, movieTimescale: movieTimescale) { info.tracks.append(track) }
            case "udta":
                info.metadata += parseUserData(box.payload)
            case "meta":
                info.metadata += parseMeta(box.payload)
            case "mvex":
                info.canContainFragments = true
            default: break
            }
        }
        guard info.duration.isValid || !info.tracks.isEmpty else { return nil }
        // iTunes' gapless entry: the first encoded audio track plays `length` frames after its priming.
        if let gapless = gapless(moov), let i = info.tracks.firstIndex(where: { $0.mediaType == .audio && !$0.mediaStart.isValid }) {
            let scale = info.tracks[i].timescale
            info.tracks[i].timeRange = CMTimeRange(start: .zero, duration: CMTime(value: gapless.length, timescale: scale))
            info.tracks[i].mediaStart = CMTime(value: gapless.priming, timescale: scale)
            info.duration = info.tracks.map(\.timeRange.end).filter(\.isNumeric).max() ?? info.duration
        }
        if !info.duration.isNumeric || info.duration == .zero, info.canContainFragments {
            let longest = info.tracks.map(\.timeRange.duration).filter(\.isNumeric).max()
            if let longest { info.duration = longest }
        }
        return info
    }

    /// The priming, padding and length (in frames) of an iTunes `iTunSMPB` entry in the movie's metadata.
    static func gapless(_ moov: Data) -> (priming: Int64, padding: Int64, length: Int64)? {
        guard let name = moov.range(of: Data("iTunSMPB".utf8)),
              let data = moov.range(of: Data("data".utf8), in: name.upperBound..<moov.endIndex), data.lowerBound - name.upperBound <= 8,
              data.lowerBound - moov.startIndex >= 4 else { return nil }
        let sizeBytes = moov[(data.lowerBound - 4)..<data.lowerBound]
        let size = sizeBytes.reduce(0) { $0 << 8 | Int($1) }
        let textStart = data.upperBound + 8, textEnd = data.lowerBound - 4 + size
        guard size > 16, textEnd <= moov.endIndex, textStart < textEnd else { return nil }
        let fields = String(decoding: moov[textStart..<textEnd], as: UTF8.self).split(separator: " ").compactMap { Int64($0, radix: 16) }
        guard fields.count >= 4, fields[3] > 0 else { return nil }
        return (fields[1], fields[2], fields[3])
    }

    private static func parseTrak(_ data: Data, movieTimescale: Int32) -> _TrackInfo? {
        var track = _TrackInfo()
        var trackDuration: UInt64 = 0
        // The edit list: the empty lead, the edits' length (movie timescale) and the first edit's media time.
        var editLead: Int64 = 0, editLength: Int64 = 0
        var editMediaTime: Int64?
        var reader = _Bytes(data)
        while let box = reader.nextBox() {
            switch box.type {
            case "tkhd":
                var b = _Bytes(box.payload)
                let version = b.u8()
                let flags = UInt32(b.u8()) << 16 | UInt32(b.u8()) << 8 | UInt32(b.u8())
                track.isEnabled = flags & 1 != 0
                if version == 1 {
                    b.skip(16); track.trackID = Int32(bitPattern: b.u32()); b.skip(4); trackDuration = b.u64()
                } else {
                    b.skip(8); track.trackID = Int32(bitPattern: b.u32()); b.skip(4); trackDuration = UInt64(b.u32())
                }
                b.skip(8 + 2)
                track.alternateGroup = Int16(bitPattern: b.u16())
                track.volume = Float(b.fixed16())
                b.skip(2)
                track.preferredTransform = b.matrix()
                track.naturalSize = CGSize(width: b.fixed32(), height: b.fixed32())
            case "mdia":
                parseMdia(box.payload, into: &track)
            case "edts":
                var e = _Bytes(box.payload)
                while let elst = e.nextBox() {
                    guard elst.type == "elst" else { continue }
                    var b = _Bytes(elst.payload)
                    let version = b.u8(); b.skip(3)
                    let count = b.u32()
                    for _ in 0..<min(count, 1024) {
                        let segment = version == 1 ? Int64(bitPattern: b.u64()) : Int64(b.u32())
                        let mediaTime = version == 1 ? Int64(bitPattern: b.u64()) : Int64(Int32(bitPattern: b.u32()))
                        b.skip(4)
                        if mediaTime == -1 {
                            if editMediaTime == nil { editLead += segment }
                        } else {
                            if editMediaTime == nil { editMediaTime = mediaTime }
                            editLength += segment
                        }
                    }
                }
            case "udta":
                track.metadata += parseUserData(box.payload)
            case "meta":
                track.metadata += parseMeta(box.payload)
            case "tref":
                var refs = _Bytes(box.payload)
                while let ref = refs.nextBox() {
                    var ids = _Bytes(ref.payload)
                    var list: [Int32] = []
                    while ids.remaining >= 4 { list.append(Int32(bitPattern: ids.u32())) }
                    let type: AVAssetTrack.AssociationType
                    switch ref.type {
                    case "chap": type = .chapterList
                    case "tmcd": type = .timecode
                    case "fall": type = .audioFallback
                    case "forc": type = .forcedSubtitlesOnly
                    case "folw": type = .selectionFollower
                    case "cdsc": type = .metadataReferent
                    default: type = AVAssetTrack.AssociationType(rawValue: ref.type)
                    }
                    track.associations[type, default: []] += list
                }
            default: break
            }
        }
        guard track.trackID != 0 else { return nil }
        // As iOS does, an edit list sets the track's time range and where its media starts.
        if let mediaTime = editMediaTime, editLength > 0 {
            track.timeRange = CMTimeRange(start: CMTime(value: editLead, timescale: movieTimescale),
                                          duration: CMTime(value: editLength, timescale: movieTimescale))
            if mediaTime > 0 { track.mediaStart = CMTime(value: mediaTime, timescale: track.timescale) }
        }
        if !track.timeRange.duration.isNumeric || track.timeRange.duration == .zero, trackDuration > 0 {
            track.timeRange = CMTimeRange(start: .zero, duration: CMTime(value: Int64(clamping: trackDuration), timescale: movieTimescale))
        }
        let seconds = track.timeRange.duration.seconds
        if track.sampleCount > 0, seconds > 0 {
            if track.mediaType == .video { track.nominalFrameRate = Float(Double(track.sampleCount) / seconds) }
            track.estimatedDataRate = Float(Double(track.totalSampleDataLength) * 8 / seconds)
        }
        return track
    }

    private static func parseMdia(_ data: Data, into track: inout _TrackInfo) {
        var reader = _Bytes(data)
        var mediaDuration: UInt64 = 0
        while let box = reader.nextBox() {
            switch box.type {
            case "mdhd":
                var b = _Bytes(box.payload)
                let version = b.u8(); b.skip(3)
                let scale: UInt32
                if version == 1 { b.skip(16); scale = b.u32(); mediaDuration = b.u64() } else { b.skip(8); scale = b.u32(); mediaDuration = UInt64(b.u32()) }
                track.timescale = Int32(clamping: scale == 0 ? 600 : scale)
                let packed = b.u16()
                if packed != 0 && packed != 0x7FFF && packed < 0x400 {
                    // A Macintosh language code; 0 is English.
                    track.languageCode = packed == 0 ? "eng" : nil
                } else if packed >= 0x400 {
                    let chars = [(packed >> 10) & 31, (packed >> 5) & 31, packed & 31].map { Character(Unicode.Scalar(UInt8($0 + 0x60))) }
                    let code = String(chars)
                    if code != "und" { track.languageCode = code }
                }
            case "hdlr":
                var b = _Bytes(box.payload)
                b.skip(8)
                track.mediaType = AVMediaType(handler: b.fourCC())
            case "elng":
                var b = _Bytes(box.payload)
                b.skip(4)
                track.extendedLanguageTag = b.cString()
            case "minf":
                var minf = _Bytes(box.payload)
                while let m = minf.nextBox() {
                    if m.type == "stbl" { parseStbl(m.payload, into: &track) }
                }
            default: break
            }
        }
        if mediaDuration > 0 {
            track.timeRange = CMTimeRange(start: .zero, duration: CMTime(value: Int64(clamping: mediaDuration), timescale: track.timescale))
        }
        if track.extendedLanguageTag == nil, let code = track.languageCode { track.extendedLanguageTag = _AssetInfo.languageTag(code) }
    }

    private static func parseStbl(_ data: Data, into track: inout _TrackInfo) {
        var reader = _Bytes(data)
        while let box = reader.nextBox() {
            var b = _Bytes(box.payload)
            switch box.type {
            case "stsd":
                b.skip(8)
                guard let entry = b.nextBox() else { break }
                track.codec = entry.type
                var e = _Bytes(entry.payload)
                if track.mediaType == .video, entry.payload.count >= 28 {
                    e.skip(24)
                    let width = e.u16(), height = e.u16()
                    if track.naturalSize == .zero { track.naturalSize = CGSize(width: Int(width), height: Int(height)) }
                } else if track.mediaType == .audio, entry.payload.count >= 28 {
                    e.skip(16)
                    track.channelCount = Int(e.u16())
                    e.skip(6)
                    track.sampleRate = Double(e.u32() >> 16)
                }
            case "stts":
                b.skip(4)
                let count = b.u32()
                var samples: UInt64 = 0
                var minDelta = UInt32.max
                for _ in 0..<min(count, 1 << 20) where b.remaining >= 8 {
                    let n = b.u32(), delta = b.u32()
                    samples += UInt64(n)
                    if delta > 0 { minDelta = min(minDelta, delta) }
                }
                track.sampleCount = Int(clamping: samples)
                if minDelta != .max { track.minFrameDuration = CMTime(value: Int64(minDelta), timescale: track.timescale) }
            case "stsz", "stz2":
                b.skip(4)
                if box.type == "stsz" {
                    let fixed = b.u32(), count = b.u32()
                    if fixed != 0 {
                        track.totalSampleDataLength = Int64(fixed) * Int64(count)
                    } else {
                        var total: Int64 = 0
                        for _ in 0..<count where b.remaining >= 4 { total += Int64(b.u32()) }
                        track.totalSampleDataLength = total
                    }
                }
            case "ctts":
                track.requiresFrameReordering = true
            default: break
            }
        }
    }

    // MARK: Metadata

    /// A `meta` box: a handler, then `keys` and `ilst` (QuickTime metadata) or an `ilst` (iTunes).
    static func parseMeta(_ data: Data) -> [AVMetadataItem] {
        var reader = _Bytes(data)
        // ISO's `meta` is a full box (4 bytes of version and flags); QuickTime's isn't.
        if data.count >= 8, reader.peekType(at: 0) != "hdlr" { reader.skip(4) }
        var handler = ""
        var keys: [String] = []
        var items: [AVMetadataItem] = []
        while let box = reader.nextBox() {
            var b = _Bytes(box.payload)
            switch box.type {
            case "hdlr":
                b.skip(8); handler = b.fourCC()
            case "keys":
                b.skip(4)
                let count = b.u32()
                for _ in 0..<count where b.remaining >= 8 {
                    let size = Int(b.u32())
                    b.skip(4)
                    keys.append(b.string(max(0, size - 8)))
                }
            case "ilst":
                while let entry = b.nextBox() {
                    let key: String
                    let space: AVMetadataKeySpace
                    if handler == "mdta" {
                        let index = entry.typeCode
                        guard index >= 1, Int(index) <= keys.count else { continue }
                        key = keys[Int(index) - 1]
                        space = .quickTimeMetadata
                    } else {
                        key = entry.type
                        space = .iTunes
                    }
                    var inner = _Bytes(entry.payload)
                    while let d = inner.nextBox() {
                        guard d.type == "data" else { continue }
                        var v = _Bytes(d.payload)
                        let type = v.u32() & 0xFFFFFF
                        let locale = v.u32()
                        let item = AVMetadataItem(_key: key, keySpace: space, rawType: type, payload: v.rest(),
                                                  locale: locale, fourCC: space == .iTunes ? entry.typeCode : nil)
                        items.append(item)
                    }
                }
            default: break
            }
        }
        return items
    }

    /// `udta`: QuickTime user data (`©xyz` strings with a language) and a `meta` with iTunes items.
    static func parseUserData(_ data: Data) -> [AVMetadataItem] {
        var reader = _Bytes(data)
        var items: [AVMetadataItem] = []
        while let box = reader.nextBox() {
            if box.type == "meta" {
                items += parseMeta(box.payload)
            } else if box.typeCode >> 24 == 0xA9 {
                var b = _Bytes(box.payload)
                // Text items: a 16-bit length and a Macintosh or packed ISO language code, then the text.
                while b.remaining >= 4 {
                    let length = Int(b.u16())
                    let language = b.u16()
                    guard length <= b.remaining else { break }
                    let text = b.string(length)
                    items.append(AVMetadataItem(_key: box.type, keySpace: .quickTimeUserData, rawType: 1, payload: Data(text.utf8),
                                                locale: UInt32(language), fourCC: box.typeCode))
                }
            } else if ["titl", "auth", "cprt", "dscp", "perf", "gnre", "albm", "yrrc", "loci", "kywd", "date"].contains(box.type) {
                // 3GPP and ISO user data: a full box, a packed language code, then UTF-8 text.
                var b = _Bytes(box.payload)
                b.skip(4)
                guard b.remaining >= 2 else { continue }
                let language = b.u16()
                let text = box.type == "date" ? b.string(b.remaining) : b.cString() ?? ""
                items.append(AVMetadataItem(_key: box.type, keySpace: .isoUserData, rawType: 1, payload: Data(text.utf8),
                                            locale: UInt32(language), fourCC: box.typeCode))
            }
        }
        return items
    }
}

extension AVMediaType {
    init(handler: String) {
        switch handler {
        case "vide": self = .video
        case "soun": self = .audio
        case "text": self = .text
        case "sbtl", "subt": self = .subtitle
        case "clcp": self = .closedCaption
        case "tmcd": self = .timecode
        case "meta", "mdta": self = .metadata
        default: self = AVMediaType(rawValue: handler)
        }
    }
}

/// A big-endian cursor over bytes.
struct _Bytes {
    let data: Data
    var position: Int

    init(_ data: Data) {
        self.data = data
        position = data.startIndex
    }

    var remaining: Int { data.endIndex - position }

    mutating func skip(_ n: Int) { position = min(data.endIndex, position + max(0, n)) }

    mutating func u8() -> UInt8 {
        guard remaining >= 1 else { return 0 }
        defer { position += 1 }
        return data[position]
    }
    mutating func u16() -> UInt16 { UInt16(u8()) << 8 | UInt16(u8()) }
    mutating func u32() -> UInt32 { UInt32(u16()) << 16 | UInt32(u16()) }
    mutating func u64() -> UInt64 { UInt64(u32()) << 32 | UInt64(u32()) }
    mutating func fixed32() -> Double { Double(Int32(bitPattern: u32())) / 65536 }
    mutating func fixed16() -> Double { Double(Int16(bitPattern: u16())) / 256 }
    /// A 3×3 matrix: a, b, u, c, d, v, tx, ty, w; u, v and w are 2.30 numbers.
    mutating func matrix() -> CGAffineTransform {
        let a = fixed32(), b = fixed32(); skip(4)
        let c = fixed32(), d = fixed32(); skip(4)
        let tx = fixed32(), ty = fixed32(); skip(4)
        return CGAffineTransform(a: a, b: b, c: c, d: d, tx: tx, ty: ty)
    }
    mutating func fourCC() -> String { string(4, encoding: .isoLatin1) }
    mutating func string(_ count: Int, encoding: String.Encoding = .utf8) -> String {
        let n = min(count, remaining)
        defer { position += n }
        let bytes = data[position..<position + n]
        return String(data: bytes, encoding: encoding) ?? String(decoding: bytes, as: UTF8.self)
    }
    mutating func cString() -> String? {
        guard remaining > 0 else { return nil }
        let end = data[position...].firstIndex(of: 0) ?? data.endIndex
        let text = String(decoding: data[position..<end], as: UTF8.self)
        position = min(data.endIndex, end + 1)
        return text
    }
    mutating func rest() -> Data {
        defer { position = data.endIndex }
        return Data(data[position...])
    }
    func peekType(at offset: Int) -> String {
        let start = position + offset
        guard start + 8 <= data.endIndex else { return "" }
        return String(data: data[start + 4..<start + 8], encoding: .isoLatin1) ?? ""
    }

    struct Box {
        var type: String
        var typeCode: UInt32
        var payload: Data
    }

    /// The next box, or nil at the end or at a malformed box.
    mutating func nextBox() -> Box? {
        guard remaining >= 8 else { return nil }
        let start = position
        var size = UInt64(u32())
        let code = u32()
        var header = 8
        if size == 1 {
            size = u64()
            header = 16
        } else if size == 0 {
            size = UInt64(data.endIndex - start)
        }
        guard size >= UInt64(header), size <= UInt64(data.endIndex - start) else {
            position = data.endIndex
            return nil
        }
        let end = start + Int(size)
        let payload = Data(data[(start + header)..<end])
        position = end
        let bytes = [UInt8(code >> 24), UInt8(code >> 16 & 0xFF), UInt8(code >> 8 & 0xFF), UInt8(code & 0xFF)]
        return Box(type: String(bytes: bytes, encoding: .isoLatin1) ?? "", typeCode: code, payload: payload)
    }
}
