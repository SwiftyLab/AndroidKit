import Foundation
import CoreGraphics
import CoreMedia

// Writes ISO base media (MP4, M4A, M4V, 3GP) and QuickTime movie files in Swift, for AVAssetWriter: sample data
// goes into an `mdat` box as it's appended, and the `moov` box with each track's sample tables is written when the
// file is finished (before the media data when it's optimized for network use). Linear PCM goes into WAVE, AIFF
// and CAF files too.

/// A track being written.
final class _MovieTrack {
    struct Sample {
        var size: Int
        var decodeTime: Int64
        var duration: Int64
        var compositionOffset: Int64
        var isSync: Bool
        var dependency: UInt8
        var description: Int
    }

    struct Chunk {
        var offset: Int64
        var sampleCount: Int
        var description: Int
    }

    let id: UInt32
    let mediaType: AVMediaType
    var timescale: Int32
    var formats: [CMFormatDescription] = []
    var samples: [Sample] = []
    var chunks: [Chunk] = []
    var isPCM = false
    var pcmFrames: Int64 = 0
    /// Presentation time (track timescale) of the earliest sample, and the first decode time.
    var firstDecode: Int64?
    var earliestPresentation: Int64?
    // Track settings.
    var enabled = true
    var language: String?
    var extendedLanguageTag: String?
    var naturalSize: CGSize = .zero
    var transform: CGAffineTransform = .identity
    var volume: Float = 1
    var alternateGroup: Int16 = 0
    var layer: Int16 = 0
    var references: [String: [UInt32]] = [:]
    var metadata: [AVMetadataItem] = []
    /// Encoded audio: the encoder's priming frames at the start, and how many frames play after them.
    var priming: Int64 = 0
    var presentedFrames: Int64?

    init(id: UInt32, mediaType: AVMediaType, timescale: Int32) {
        self.id = id
        self.mediaType = mediaType
        self.timescale = timescale
    }

    var mediaDuration: Int64 {
        if isPCM { return pcmFrames }
        guard let last = samples.last, let first = firstDecode else { return 0 }
        return last.decodeTime + last.duration - first
    }

    func index(of format: CMFormatDescription) -> Int {
        if let i = formats.firstIndex(where: { $0 == format }) { return i }
        formats.append(format)
        return formats.count - 1
    }
}

/// The boxes of a movie file.
final class _MovieFile {
    let url: URL
    let fileType: AVFileType
    let quickTime: Bool
    private let handle: FileHandle
    private var dataStart: Int64 = 0
    private var position: Int64 = 0
    var tracks: [_MovieTrack] = []
    var movieTimescale: Int32 = 600
    var metadata: [AVMetadataItem] = []
    var optimizeForNetwork = false
    var creation = Date()

    init(url: URL, fileType: AVFileType) throws {
        self.url = url
        self.fileType = fileType
        quickTime = fileType == .mov
        guard FileManager.default.createFile(atPath: url.path, contents: nil) else {
            throw _writerError("The file couldn't be created", code: .noDataCaptured)
        }
        handle = try FileHandle(forWritingTo: url)
        let ftyp = Self.ftyp(fileType)
        try handle.write(contentsOf: ftyp)
        // A 64-bit `mdat` header, whose size is written at the end.
        var mdat = _BoxWriter()
        mdat.u32(1); mdat.fourCC("mdat"); mdat.u64(0)
        try handle.write(contentsOf: mdat.data)
        dataStart = Int64(ftyp.count)
        position = Int64(ftyp.count + 16)
    }

    static func ftyp(_ type: AVFileType) -> Data {
        let (major, compatible): (String, [String])
        switch type {
        case .mov: (major, compatible) = ("qt  ", ["qt  "])
        case .m4a: (major, compatible) = ("M4A ", ["M4A ", "mp42", "isom"])
        case .m4v: (major, compatible) = ("M4V ", ["M4V ", "mp42", "isom"])
        case .mobile3GPP: (major, compatible) = ("3gp4", ["3gp4", "isom"])
        case .mobile3GPP2: (major, compatible) = ("3g2a", ["3g2a", "isom"])
        default: (major, compatible) = ("isom", ["isom", "iso2", "mp41"])
        }
        var b = _BoxWriter()
        b.box("ftyp") { b in
            b.fourCC(major); b.u32(type == .mov ? 0x2005_0300 : 0x200)
            for c in compatible { b.fourCC(c) }
        }
        return b.data
    }

    /// Appends sample data; returns where it starts in the file.
    func write(_ data: Data) throws -> Int64 {
        let at = position
        try handle.write(contentsOf: data)
        position += Int64(data.count)
        return at
    }

    func close() { try? handle.close() }

    /// Writes the movie header and closes the file.
    func finish() throws {
        let mdatSize = UInt64(position - dataStart)
        if optimizeForNetwork {
            // Header first: the chunk offsets move down by the header's size.
            let header = moov(offsetDelta: 0)
            let delta = Int64(header.count)
            let moved = moov(offsetDelta: delta)
            try handle.close()
            let temporary = url.deletingLastPathComponent().appendingPathComponent(".\(url.lastPathComponent).\(UUID().uuidString)")
            let input = try FileHandle(forReadingFrom: url)
            defer { try? input.close() }
            FileManager.default.createFile(atPath: temporary.path, contents: nil)
            let output = try FileHandle(forWritingTo: temporary)
            let ftyp = try input.read(upToCount: Int(dataStart)) ?? Data()
            try output.write(contentsOf: ftyp)
            try output.write(contentsOf: moved)
            var size = _BoxWriter()
            size.u32(1); size.fourCC("mdat"); size.u64(mdatSize)
            try output.write(contentsOf: size.data)
            try input.seek(toOffset: UInt64(dataStart + 16))
            while let chunk = try input.read(upToCount: 1 << 20), !chunk.isEmpty { try output.write(contentsOf: chunk) }
            try output.close()
            _ = try FileManager.default.replaceItemAt(url, withItemAt: temporary)
            return
        }
        try handle.write(contentsOf: moov(offsetDelta: 0))
        try handle.seek(toOffset: UInt64(dataStart + 8))
        var size = _BoxWriter()
        size.u64(mdatSize)
        try handle.write(contentsOf: size.data)
        try handle.close()
    }

    // MARK: Header

    private var seconds1904: UInt32 { UInt32(clamping: Int64(creation.timeIntervalSince1970) + 2_082_844_800) }

    /// Gapless audio in an M4A file is described as iTunes does (`iTunSMPB`), elsewhere by an edit list.
    private var gaplessAsITunes: Bool { fileType == .m4a }

    func movieDuration(_ track: _MovieTrack) -> Int64 {
        var media = track.mediaDuration
        if let presented = track.presentedFrames, !gaplessAsITunes { media = presented }
        return Int64((Double(media) * Double(movieTimescale) / Double(max(track.timescale, 1))).rounded())
    }

    /// iTunes' gapless playback entry for the first encoded audio track: priming, padding and length, in hex.
    private var gaplessEntry: Data? {
        guard gaplessAsITunes, let t = tracks.first(where: { $0.presentedFrames != nil }), let length = t.presentedFrames else { return nil }
        let padding = max(0, t.mediaDuration - t.priming - length)
        var fields = [" 00000000", String(format: " %08X", t.priming), String(format: " %08X", padding), String(format: " %016llX", length)]
        fields += Array(repeating: " 00000000", count: 8)
        let text = Data(fields.joined().utf8)
        var b = _BoxWriter()
        b.box("----") { b in
            b.fullBox("mean", version: 0, flags: 0) { b in b.raw(Data("com.apple.iTunes".utf8)) }
            b.fullBox("name", version: 0, flags: 0) { b in b.raw(Data("iTunSMPB".utf8)) }
            b.box("data") { b in b.u32(1); b.u32(0); b.raw(text) }
        }
        return b.data
    }

    func moov(offsetDelta: Int64) -> Data {
        var b = _BoxWriter()
        let written = tracks.filter { !$0.samples.isEmpty || $0.pcmFrames > 0 }
        let duration = written.map(movieDuration).max() ?? 0
        b.box("moov") { b in
            b.fullBox("mvhd", version: 0, flags: 0) { b in
                b.u32(seconds1904); b.u32(seconds1904)
                b.u32(UInt32(movieTimescale)); b.u32(UInt32(clamping: duration))
                b.u32(0x0001_0000); b.u16(0x0100); b.zeros(10)
                b.matrix(.identity)
                b.zeros(24)
                b.u32((tracks.map(\.id).max() ?? 0) + 1)
            }
            for track in written { self.trak(track, into: &b, offsetDelta: offsetDelta) }
            if let meta = _MovieMetadata.movieBox(metadata, quickTime: quickTime, extraITunesEntry: gaplessEntry) { b.raw(meta) }
        }
        return b.data
    }

    private func trak(_ t: _MovieTrack, into b: inout _BoxWriter, offsetDelta: Int64) {
        b.box("trak") { b in
            b.fullBox("tkhd", version: 0, flags: t.enabled ? 3 : 2) { b in
                b.u32(seconds1904); b.u32(seconds1904)
                b.u32(t.id); b.u32(0)
                b.u32(UInt32(clamping: movieDuration(t)))
                b.zeros(8)
                b.u16(UInt16(bitPattern: t.layer)); b.u16(UInt16(bitPattern: t.alternateGroup))
                b.u16(t.mediaType == .audio ? UInt16(max(0, min(Float(255), t.volume * 256))) : 0); b.u16(0)
                b.matrix(t.transform)
                b.fixed32(t.mediaType == .video ? t.naturalSize.width : 0)
                b.fixed32(t.mediaType == .video ? t.naturalSize.height : 0)
            }
            if !t.references.isEmpty {
                b.box("tref") { b in
                    for (type, ids) in t.references.sorted(by: { $0.key < $1.key }) {
                        b.box(type) { b in for id in ids { b.u32(id) } }
                    }
                }
            }
            // Where the media starts: an empty edit for a track that starts late, and the media time at the start.
            let start = t.earliestPresentation ?? 0
            let first = t.isPCM ? 0 : (t.firstDecode ?? 0)
            let media = t.mediaDuration
            if t.presentedFrames != nil {
                // Encoded audio: the edit skips the priming and ends before the padding (not in M4A, whose
                // iTunSMPB entry says so instead).
                if !gaplessAsITunes {
                    b.box("edts") { b in
                        // A track that starts after the session starts waits in an empty edit first.
                        let lead = Int64((Double(max(first, 0)) * Double(movieTimescale) / Double(max(t.timescale, 1))).rounded())
                        b.fullBox("elst", version: 0, flags: 0) { b in
                            b.u32(lead > 0 ? 2 : 1)
                            if lead > 0 { b.u32(UInt32(clamping: lead)); b.u32(UInt32(bitPattern: -1)); b.u32(0x0001_0000) }
                            b.u32(UInt32(clamping: movieDuration(t))); b.u32(UInt32(clamping: t.priming)); b.u32(0x0001_0000)
                        }
                    }
                }
            } else {
                b.box("edts") { b in
                    let lead = t.isPCM ? 0 : Int64((Double(max(start, 0)) * Double(movieTimescale) / Double(max(t.timescale, 1))).rounded())
                    b.fullBox("elst", version: 0, flags: 0) { b in
                        b.u32(lead > 0 ? 2 : 1)
                        if lead > 0 { b.u32(UInt32(clamping: lead)); b.u32(UInt32(bitPattern: -1)); b.u32(0x0001_0000) }
                        let shown = Int64((Double(media - (start - first)) * Double(movieTimescale) / Double(max(t.timescale, 1))).rounded())
                        b.u32(UInt32(clamping: max(shown, 0))); b.u32(UInt32(clamping: start - first)); b.u32(0x0001_0000)
                    }
                }
            }
            b.box("mdia") { b in
                b.fullBox("mdhd", version: 0, flags: 0) { b in
                    b.u32(seconds1904); b.u32(seconds1904)
                    b.u32(UInt32(t.timescale)); b.u32(UInt32(clamping: media))
                    b.u16(Self.packedLanguage(t.language)); b.u16(0)
                }
                let (handler, name) = Self.handler(t.mediaType)
                b.fullBox("hdlr", version: 0, flags: 0) { b in
                    b.fourCC(quickTime ? "mhlr" : "\0\0\0\0"); b.fourCC(handler); b.zeros(12)
                    if quickTime { b.u8(UInt8(name.utf8.count)); b.raw(Data(name.utf8)) } else { b.raw(Data(name.utf8)); b.u8(0) }
                }
                if let tag = t.extendedLanguageTag { b.fullBox("elng", version: 0, flags: 0) { b in b.raw(Data(tag.utf8)); b.u8(0) } }
                b.box("minf") { b in
                    switch t.mediaType {
                    case .video: b.fullBox("vmhd", version: 0, flags: 1) { b in b.zeros(8) }
                    case .audio: b.fullBox("smhd", version: 0, flags: 0) { b in b.zeros(4) }
                    default: b.fullBox("nmhd", version: 0, flags: 0) { _ in }
                    }
                    if quickTime {
                        b.fullBox("hdlr", version: 0, flags: 0) { b in
                            b.fourCC("dhlr"); b.fourCC("url "); b.zeros(12); b.u8(0)
                        }
                    }
                    b.box("dinf") { b in
                        b.fullBox("dref", version: 0, flags: 0) { b in
                            b.u32(1)
                            b.fullBox("url ", version: 0, flags: 1) { _ in }
                        }
                    }
                    self.stbl(t, into: &b, offsetDelta: offsetDelta)
                }
            }
            if let meta = _MovieMetadata.trackBox(t.metadata, quickTime: quickTime) { b.raw(meta) }
        }
    }

    private func stbl(_ t: _MovieTrack, into b: inout _BoxWriter, offsetDelta: Int64) {
        b.box("stbl") { b in
            b.fullBox("stsd", version: 0, flags: 0) { b in
                b.u32(UInt32(t.formats.count))
                for f in t.formats { b.raw(self.sampleDescription(f, t)) }
            }
            if t.isPCM {
                let legacy = _MovieFile.legacyPCMLayout(self.sampleDescription(t.formats[0], t))
                let bpf = Int(t.formats[0].audioStreamBasicDescription?.mBytesPerFrame ?? 1)
                b.fullBox("stts", version: 0, flags: 0) { b in b.u32(1); b.u32(UInt32(clamping: t.pcmFrames)); b.u32(1) }
                stsc(t, into: &b)
                b.fullBox("stsz", version: 0, flags: 0) { b in b.u32(legacy ? 1 : UInt32(bpf)); b.u32(UInt32(clamping: t.pcmFrames)) }
            } else {
                var runs: [(UInt32, UInt32)] = []
                for s in t.samples {
                    let d = UInt32(clamping: max(s.duration, 0))
                    if let last = runs.last, last.1 == d { runs[runs.count - 1].0 += 1 } else { runs.append((1, d)) }
                }
                b.fullBox("stts", version: 0, flags: 0) { b in b.u32(UInt32(runs.count)); for r in runs { b.u32(r.0); b.u32(r.1) } }
                if t.samples.contains(where: { $0.compositionOffset != 0 }) {
                    var c: [(UInt32, Int32)] = []
                    for s in t.samples {
                        let o = Int32(clamping: s.compositionOffset)
                        if let last = c.last, last.1 == o { c[c.count - 1].0 += 1 } else { c.append((1, o)) }
                    }
                    b.fullBox("ctts", version: 1, flags: 0) { b in b.u32(UInt32(c.count)); for r in c { b.u32(r.0); b.u32(UInt32(bitPattern: r.1)) } }
                }
                if t.mediaType == .video, t.samples.contains(where: { !$0.isSync }) {
                    let sync = t.samples.indices.filter { t.samples[$0].isSync }
                    b.fullBox("stss", version: 0, flags: 0) { b in b.u32(UInt32(sync.count)); for i in sync { b.u32(UInt32(i + 1)) } }
                }
                if t.samples.contains(where: { $0.dependency != 0 }) {
                    b.fullBox("sdtp", version: 0, flags: 0) { b in for s in t.samples { b.u8(s.dependency) } }
                }
                stsc(t, into: &b)
                let sizes = t.samples.map(\.size)
                let uniform = sizes.allSatisfy { $0 == sizes.first }
                b.fullBox("stsz", version: 0, flags: 0) { b in
                    b.u32(uniform ? UInt32(sizes.first ?? 0) : 0); b.u32(UInt32(sizes.count))
                    if !uniform { for s in sizes { b.u32(UInt32(s)) } }
                }
            }
            let large = (t.chunks.last?.offset ?? 0) + offsetDelta > Int64(UInt32.max)
            b.fullBox(large ? "co64" : "stco", version: 0, flags: 0) { b in
                b.u32(UInt32(t.chunks.count))
                for c in t.chunks { if large { b.u64(UInt64(c.offset + offsetDelta)) } else { b.u32(UInt32(c.offset + offsetDelta)) } }
            }
            if t.presentedFrames != nil, !t.samples.isEmpty {
                // AAC decodes cleanly from the packet before any packet: a roll distance of -1 for every sample.
                b.fullBox("sgpd", version: 1, flags: 0) { b in b.fourCC("roll"); b.u32(2); b.u32(1); b.u16(0xFFFF) }
                b.fullBox("sbgp", version: 0, flags: 0) { b in b.fourCC("roll"); b.u32(1); b.u32(UInt32(t.samples.count)); b.u32(1) }
            }
        }
    }

    private func stsc(_ t: _MovieTrack, into b: inout _BoxWriter) {
        var runs: [(first: UInt32, count: UInt32, description: UInt32)] = []
        for (i, c) in t.chunks.enumerated() {
            let count = UInt32(c.sampleCount), d = UInt32(c.description + 1)
            if let last = runs.last, last.count == count, last.description == d { continue }
            runs.append((UInt32(i + 1), count, d))
        }
        b.fullBox("stsc", version: 0, flags: 0) { b in
            b.u32(UInt32(runs.count))
            for r in runs { b.u32(r.first); b.u32(r.count); b.u32(r.description) }
        }
    }

    /// A format's sample entry, through Core Media's sample description writers.
    func sampleDescription(_ f: CMFormatDescription, _ t: _MovieTrack) -> Data {
        var block: CMBlockBuffer?
        switch t.mediaType {
        case .video:
            _ = CMVideoFormatDescriptionCopyAsBigEndianImageDescriptionBlockBuffer(allocator: nil, videoFormatDescription: f, stringEncoding: 0x0800_0100,
                                                                                   flavor: quickTime ? nil : .isoFamily, blockBufferOut: &block)
        case .audio:
            _ = CMAudioFormatDescriptionCopyAsBigEndianSoundDescriptionBlockBuffer(allocator: nil, audioFormatDescription: f,
                                                                                   flavor: quickTime ? nil : .isoFamily, blockBufferOut: &block)
        case .text, .subtitle:
            _ = CMTextFormatDescriptionCopyAsBigEndianTextDescriptionBlockBuffer(allocator: nil, textFormatDescription: f, flavor: nil, blockBufferOut: &block)
        case .metadata:
            _ = CMMetadataFormatDescriptionCopyAsBigEndianMetadataDescriptionBlockBuffer(allocator: nil, metadataFormatDescription: f, flavor: nil,
                                                                                         blockBufferOut: &block)
        case .timecode:
            _ = CMTimeCodeFormatDescriptionCopyAsBigEndianTimeCodeDescriptionBlockBuffer(allocator: nil, timeCodeFormatDescription: f, flavor: nil,
                                                                                         blockBufferOut: &block)
        case .closedCaption:
            _ = CMClosedCaptionFormatDescriptionCopyAsBigEndianClosedCaptionDescriptionBlockBuffer(allocator: nil, closedCaptionFormatDescription: f,
                                                                                                   flavor: nil, blockBufferOut: &block)
        default: break
        }
        if let block, let bytes = try? block.dataBytes() { return bytes }
        // A bare entry of the subtype.
        var b = _BoxWriter()
        b.u32(16); b.u32(f.mediaSubType.rawValue); b.zeros(6); b.u16(1)
        return b.data
    }

    static func legacyPCMLayout(_ entry: Data) -> Bool {
        guard let block = try? _blockBuffer(entry) else { return false }
        return CMDoesBigEndianSoundDescriptionRequireLegacyCBRSampleTableLayout(block, flavor: nil)
    }

    static func handler(_ type: AVMediaType) -> (String, String) {
        switch type {
        case .video: return ("vide", "Core Media Video")
        case .audio: return ("soun", "Core Media Audio")
        case .text: return ("text", "Core Media Text")
        case .subtitle: return ("sbtl", "Core Media Subtitle")
        case .closedCaption: return ("clcp", "Core Media Closed Caption")
        case .metadata: return ("meta", "Core Media Metadata")
        case .timecode: return ("tmcd", "Core Media Time Code")
        default: return (String(type.rawValue.prefix(4)).padding(toLength: 4, withPad: " ", startingAt: 0), "Core Media")
        }
    }

    /// ISO 639-2/T letters packed in 15 bits; `und` when there's none.
    static func packedLanguage(_ code: String?) -> UInt16 {
        var letters = Array((code ?? "und").lowercased().utf8)
        if letters.count != 3 || !letters.allSatisfy({ $0 >= 0x61 && $0 <= 0x7A }) { letters = Array("und".utf8) }
        return UInt16(letters[0] - 0x60) << 10 | UInt16(letters[1] - 0x60) << 5 | UInt16(letters[2] - 0x60)
    }
}

// MARK: - Metadata

enum _MovieMetadata {
    /// iTunes atoms for the common keys.
    static let iTunesAtoms: [AVMetadataKey: String] = [
        .commonKeyTitle: "©nam", .commonKeyArtist: "©ART", .commonKeyAlbumName: "©alb", .commonKeyCreationDate: "©day",
        .commonKeyDescription: "©cmt", .commonKeyType: "©gen", .commonKeyCreator: "©wrt", .commonKeyCopyrights: "cprt",
        .commonKeyArtwork: "covr", .commonKeySoftware: "©too", .commonKeyAuthor: "©aut",
    ]

    /// QuickTime metadata keys for the common keys.
    static let quickTimeKeys: [AVMetadataKey: String] = [
        .commonKeyTitle: "com.apple.quicktime.title", .commonKeyArtist: "com.apple.quicktime.artist",
        .commonKeyAlbumName: "com.apple.quicktime.album", .commonKeyCreationDate: "com.apple.quicktime.creationdate",
        .commonKeyDescription: "com.apple.quicktime.description", .commonKeyType: "com.apple.quicktime.genre",
        .commonKeyAuthor: "com.apple.quicktime.author", .commonKeyCopyrights: "com.apple.quicktime.copyright",
        .commonKeyLocation: "com.apple.quicktime.location.ISO6709", .commonKeyMake: "com.apple.quicktime.make",
        .commonKeyModel: "com.apple.quicktime.model", .commonKeySoftware: "com.apple.quicktime.software",
        .commonKeyArtwork: "com.apple.quicktime.artwork", .commonKeyCreator: "com.apple.quicktime.author",
        .commonKeyContributor: "com.apple.quicktime.comment",
    ]

    /// An item's key in the file's key space, its value's bytes and its well-known type.
    static func entry(_ item: AVMetadataItem, quickTime: Bool) -> (key: String, value: Data, type: UInt32)? {
        let space = item.keySpace
        let keyString: String?
        if let key = item.key as? String { keyString = key } else if let key = item.key as? NSString { keyString = String(describing: key) }
        else if let n = item.key as? NSNumber {
            let v = n.uint32Value
            keyString = String(bytes: [UInt8(v >> 24), UInt8(v >> 16 & 0xFF), UInt8(v >> 8 & 0xFF), UInt8(v & 0xFF)], encoding: .isoLatin1)
        } else { keyString = nil }
        var key: String?
        if quickTime {
            if space == .quickTimeMetadata { key = keyString }
            else if let common = item.commonKey ?? (space == .common ? keyString.map(AVMetadataKey.init(rawValue:)) : nil) { key = quickTimeKeys[common] }
        } else {
            if space == .iTunes { key = keyString }
            else if let common = item.commonKey ?? (space == .common ? keyString.map(AVMetadataKey.init(rawValue:)) : nil) { key = iTunesAtoms[common] }
        }
        guard let key else { return nil }
        if let s = item.stringValue { return (key, Data(s.utf8), 1) }
        if let d = item.dataValue {
            let type: UInt32 = d.starts(with: [0x89, 0x50, 0x4E, 0x47]) ? 14 : d.starts(with: [0xFF, 0xD8]) ? 13 : 0
            return (key, d, type)
        }
        if let n = item.numberValue {
            var v = n.int32Value.bigEndian
            return (key, Data(bytes: &v, count: 4), 21)
        }
        if let date = item.dateValue { return (key, Data(ISO8601DateFormatter().string(from: date).utf8), 1) }
        return nil
    }

    static func movieBox(_ items: [AVMetadataItem], quickTime: Bool, extraITunesEntry: Data? = nil) -> Data? {
        let entries = items.compactMap { entry($0, quickTime: quickTime) }
        guard !entries.isEmpty || (extraITunesEntry != nil && !quickTime) else { return nil }
        var b = _BoxWriter()
        if quickTime {
            b.box("meta") { b in
                b.fullBox("hdlr", version: 0, flags: 0) { b in b.u32(0); b.fourCC("mdta"); b.zeros(12); b.u8(0) }
                b.fullBox("keys", version: 0, flags: 0) { b in
                    b.u32(UInt32(entries.count))
                    for e in entries { b.u32(UInt32(8 + e.key.utf8.count)); b.fourCC("mdta"); b.raw(Data(e.key.utf8)) }
                }
                b.box("ilst") { b in
                    for (i, e) in entries.enumerated() {
                        b.u32(UInt32(8 + 16 + e.value.count)); b.u32(UInt32(i + 1))
                        b.u32(UInt32(16 + e.value.count)); b.fourCC("data"); b.u32(e.type); b.u32(0); b.raw(e.value)
                    }
                }
            }
        } else {
            b.box("udta") { b in
                b.fullBox("meta", version: 0, flags: 0) { b in
                    b.fullBox("hdlr", version: 0, flags: 0) { b in b.u32(0); b.fourCC("mdir"); b.fourCC("appl"); b.zeros(8); b.u8(0) }
                    b.box("ilst") { b in
                        for e in entries {
                            b.box(e.key) { b in
                                b.u32(UInt32(16 + e.value.count)); b.fourCC("data"); b.u32(e.type); b.u32(0); b.raw(e.value)
                            }
                        }
                        if let extraITunesEntry { b.raw(extraITunesEntry) }
                    }
                }
            }
        }
        return b.data
    }

    static func trackBox(_ items: [AVMetadataItem], quickTime: Bool) -> Data? {
        guard quickTime else { return movieBox(items, quickTime: false) }
        return movieBox(items, quickTime: true)
    }
}

// MARK: - Box writing

struct _BoxWriter {
    var data = Data()

    mutating func u8(_ v: UInt8) { data.append(v) }
    mutating func u16(_ v: UInt16) { data.append(contentsOf: [UInt8(v >> 8), UInt8(v & 0xFF)]) }
    mutating func u32(_ v: UInt32) { data.append(contentsOf: [UInt8(v >> 24), UInt8(v >> 16 & 0xFF), UInt8(v >> 8 & 0xFF), UInt8(v & 0xFF)]) }
    mutating func u64(_ v: UInt64) { u32(UInt32(v >> 32)); u32(UInt32(v & 0xFFFF_FFFF)) }
    mutating func zeros(_ n: Int) { data.append(Data(count: n)) }
    mutating func raw(_ d: Data) { data.append(d) }
    mutating func fourCC(_ s: String) {
        var bytes = Array(s.unicodeScalars.map { UInt8(truncatingIfNeeded: $0.value) }.prefix(4))
        while bytes.count < 4 { bytes.append(0x20) }
        data.append(contentsOf: bytes)
    }
    mutating func fixed32(_ v: CGFloat) { u32(UInt32(bitPattern: Int32((Double(v) * 65536).rounded()))) }
    mutating func matrix(_ t: CGAffineTransform) {
        fixed32(t.a); fixed32(t.b); u32(0)
        fixed32(t.c); fixed32(t.d); u32(0)
        fixed32(t.tx); fixed32(t.ty); u32(0x4000_0000)
    }

    mutating func box(_ type: String, _ body: (inout _BoxWriter) -> Void) {
        var inner = _BoxWriter()
        body(&inner)
        u32(UInt32(8 + inner.data.count))
        fourCC(type)
        raw(inner.data)
    }

    mutating func fullBox(_ type: String, version: UInt8, flags: UInt32, _ body: (inout _BoxWriter) -> Void) {
        box(type) { b in
            b.u8(version); b.u8(UInt8(flags >> 16 & 0xFF)); b.u8(UInt8(flags >> 8 & 0xFF)); b.u8(UInt8(flags & 0xFF))
            body(&b)
        }
    }
}

// MARK: - Sound files

/// Linear PCM in a WAVE, AIFF, AIFC or CAF file.
final class _SoundFileWriter {
    let url: URL
    let fileType: AVFileType
    let format: AudioStreamBasicDescription
    private let handle: FileHandle
    private var headerSize = 0
    private var bytes: Int64 = 0

    /// The layout the file type stores: WAVE is little-endian (8-bit unsigned), AIFF big-endian, CAF either.
    static func storedFormat(_ d: AudioStreamBasicDescription, fileType: AVFileType) -> AudioStreamBasicDescription? {
        guard d.mFormatID == kAudioFormatLinearPCM, d.mFormatFlags & kAudioFormatFlagIsNonInterleaved == 0 else { return nil }
        let float = d.mFormatFlags & kAudioFormatFlagIsFloat != 0
        let big = d.mFormatFlags & kAudioFormatFlagIsBigEndian != 0
        switch fileType {
        case .wav: return big ? nil : d
        case .aiff: return float || !big && d.mBitsPerChannel > 8 ? nil : d
        case .aifc, .caf: return d
        default: return nil
        }
    }

    init(url: URL, fileType: AVFileType, format: AudioStreamBasicDescription) throws {
        self.url = url
        self.fileType = fileType
        self.format = format
        guard FileManager.default.createFile(atPath: url.path, contents: nil) else { throw _writerError("The file couldn't be created", code: .noDataCaptured) }
        handle = try FileHandle(forWritingTo: url)
        let header = self.header(dataBytes: 0)
        headerSize = header.count
        try handle.write(contentsOf: header)
    }

    func write(_ data: Data) throws {
        try handle.write(contentsOf: data)
        bytes += Int64(data.count)
    }

    func finish() throws {
        if fileType != .caf && bytes % 2 == 1 { try handle.write(contentsOf: Data([0])) }
        try handle.seek(toOffset: 0)
        try handle.write(contentsOf: header(dataBytes: bytes))
        try handle.close()
    }

    func close() { try? handle.close() }

    private func header(dataBytes: Int64) -> Data {
        let d = format
        let channels = d.mChannelsPerFrame, bits = d.mBitsPerChannel
        let float = d.mFormatFlags & kAudioFormatFlagIsFloat != 0
        switch fileType {
        case .wav:
            var b = Data()
            func le16(_ v: UInt16) { b.append(contentsOf: [UInt8(v & 0xFF), UInt8(v >> 8)]) }
            func le32(_ v: UInt32) { le16(UInt16(v & 0xFFFF)); le16(UInt16(v >> 16)) }
            b.append(Data("RIFF".utf8)); le32(UInt32(clamping: 36 + dataBytes + dataBytes % 2)); b.append(Data("WAVE".utf8))
            b.append(Data("fmt ".utf8)); le32(16)
            le16(float ? 3 : 1); le16(UInt16(channels)); le32(UInt32(d.mSampleRate)); le32(UInt32(d.mSampleRate) * d.mBytesPerFrame)
            le16(UInt16(d.mBytesPerFrame)); le16(UInt16(bits))
            b.append(Data("data".utf8)); le32(UInt32(clamping: dataBytes))
            return b
        case .caf:
            var w = _BoxWriter()
            w.fourCC("caff"); w.u16(1); w.u16(0)
            w.fourCC("desc"); w.u64(32)
            w.u64(d.mSampleRate.bitPattern); w.u32(kAudioFormatLinearPCM)
            var flags: UInt32 = float ? 1 : 0
            if d.mFormatFlags & kAudioFormatFlagIsBigEndian == 0 { flags |= 2 }
            w.u32(flags); w.u32(d.mBytesPerFrame); w.u32(1); w.u32(channels); w.u32(bits)
            w.fourCC("data"); w.u64(UInt64(dataBytes + 4)); w.u32(0)
            return w.data
        default:
            let aifc = fileType == .aifc
            let frames = UInt32(clamping: dataBytes / Int64(max(d.mBytesPerFrame, 1)))
            var w = _BoxWriter()
            let commSize: UInt32 = aifc ? 24 : 18
            let total = 4 + (aifc ? 12 : 0) + 8 + Int64(commSize) + 16 + dataBytes + dataBytes % 2
            w.fourCC("FORM"); w.u32(UInt32(clamping: total)); w.fourCC(aifc ? "AIFC" : "AIFF")
            if aifc { w.fourCC("FVER"); w.u32(4); w.u32(0xA280_5140) }
            w.fourCC("COMM"); w.u32(commSize)
            w.u16(UInt16(channels)); w.u32(frames); w.u16(UInt16(bits)); w.raw(Data(_SoundFile.extended80(d.mSampleRate)))
            if aifc {
                let type = float ? (bits == 64 ? "fl64" : "fl32") : d.mFormatFlags & kAudioFormatFlagIsBigEndian != 0 || bits == 8 ? "NONE" : "sowt"
                w.fourCC(type); w.u16(0)
            }
            w.fourCC("SSND"); w.u32(UInt32(clamping: 8 + dataBytes)); w.u32(0); w.u32(0)
            return w.data
        }
    }
}
