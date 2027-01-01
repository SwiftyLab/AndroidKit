import Foundation
import CoreMedia

// A track's samples as its file stores them: where each one is, its size and timing, whether it's a sync sample,
// and its format. AVAssetReader, AVSampleCursor and AVSampleBufferGenerator read media through these tables, which
// come from an MP4 or QuickTime file's sample tables, or from the sound data of a WAVE, AIFF or CAF file.

/// One track's samples, in decode order.
final class _SampleTable: @unchecked Sendable {
    /// One sample (for linear PCM, a run of frames stored together).
    struct Sample {
        var offset: Int64
        var size: Int
        /// Decode time and duration in the track's timescale.
        var decodeTime: Int64
        var duration: Int64
        /// Presentation time minus decode time (`ctts`).
        var compositionOffset: Int64 = 0
        /// Index into `formats`.
        var format: Int = 0
        var chunk: Int = 0
        var indexInChunk: Int = 0
        var isSync = true
        /// The `sdtp` byte: is leading (2 bits), depends on (2), is depended on (2), has redundancy (2). 0 is unknown.
        var dependency: UInt8 = 0
        /// How many frames of linear PCM the sample holds (1 for other media).
        var frames: Int = 1

        var presentationTime: Int64 { decodeTime + compositionOffset }
    }

    struct Chunk {
        var offset: Int64
        var firstSample: Int
        var sampleCount: Int
        var format: Int
    }

    let url: URL
    let trackID: CMPersistentTrackID
    let mediaType: AVMediaType
    let timescale: CMTimeScale
    let formats: [CMFormatDescription]
    let samples: [Sample]
    let chunks: [Chunk]
    /// Sample indices sorted by presentation time.
    let presentationOrder: [Int]
    /// Each sample's place in `presentationOrder`.
    let presentationRank: [Int]
    /// Subtracted from media times to give track times (the media time of the file's first edit).
    let mediaTimeShift: Int64
    /// Linear PCM, whose samples are runs of frames.
    let isPCM: Bool
    /// Bytes of one frame of linear PCM.
    let bytesPerFrame: Int

    init(url: URL, trackID: CMPersistentTrackID, mediaType: AVMediaType, timescale: CMTimeScale, formats: [CMFormatDescription],
         samples: [Sample], chunks: [Chunk], mediaTimeShift: Int64 = 0) {
        self.url = url
        self.trackID = trackID
        self.mediaType = mediaType
        self.timescale = timescale
        self.formats = formats
        self.samples = samples
        self.chunks = chunks
        self.mediaTimeShift = mediaTimeShift
        let asbd = formats.first?.audioStreamBasicDescription
        isPCM = asbd?.mFormatID == kAudioFormatLinearPCM
        bytesPerFrame = Int(asbd?.mBytesPerFrame ?? 0)
        if samples.contains(where: { $0.compositionOffset != 0 }) {
            let order = samples.indices.sorted { (samples[$0].presentationTime, $0) < (samples[$1].presentationTime, $1) }
            presentationOrder = order
            var rank = [Int](repeating: 0, count: samples.count)
            for (i, s) in order.enumerated() { rank[s] = i }
            presentationRank = rank
        } else {
            presentationOrder = Array(samples.indices)
            presentationRank = Array(samples.indices)
        }
    }

    func time(_ value: Int64) -> CMTime { CMTime(value: value - mediaTimeShift, timescale: timescale) }
    func mediaValue(_ time: CMTime) -> Int64 { CMTimeConvertScale(time, timescale: timescale, method: .roundTowardNegativeInfinity).value + mediaTimeShift }

    func presentationTime(_ i: Int) -> CMTime { time(samples[i].presentationTime) }
    func decodeTime(_ i: Int) -> CMTime { time(samples[i].decodeTime) }
    func duration(_ i: Int) -> CMTime { CMTime(value: samples[i].duration, timescale: timescale) }

    /// The sample (in decode order) whose presentation covers the time, or the nearest one.
    func sampleIndex(presentationTime t: CMTime) -> Int? {
        guard !samples.isEmpty, t.isNumeric else { return samples.isEmpty ? nil : (t == .positiveInfinity ? presentationOrder.last : presentationOrder.first) }
        let v = mediaValue(t)
        // Binary search over presentation order for the last sample starting at or before v.
        var lo = 0, hi = presentationOrder.count - 1, found = presentationOrder[0]
        while lo <= hi {
            let mid = (lo + hi) / 2
            let s = samples[presentationOrder[mid]]
            if s.presentationTime <= v { found = presentationOrder[mid]; lo = mid + 1 } else { hi = mid - 1 }
        }
        return found
    }

    /// The sample whose decode time covers the time.
    func sampleIndex(decodeTime t: CMTime) -> Int? {
        guard !samples.isEmpty else { return nil }
        guard t.isNumeric else { return t == .positiveInfinity ? samples.count - 1 : 0 }
        let v = mediaValue(t)
        var lo = 0, hi = samples.count - 1, found = 0
        while lo <= hi {
            let mid = (lo + hi) / 2
            if samples[mid].decodeTime <= v { found = mid; lo = mid + 1 } else { hi = mid - 1 }
        }
        return found
    }

    /// The nearest sync sample at or before the sample, in decode order.
    func syncSample(atOrBefore i: Int) -> Int {
        var j = i
        while j > 0 && !samples[j].isSync { j -= 1 }
        return j
    }

    var duration: CMTime {
        guard let last = samples.last else { return .zero }
        return CMTime(value: last.decodeTime + last.duration - (samples.first?.decodeTime ?? 0), timescale: timescale)
    }

    // MARK: Data

    private let handleLock = NSLock()
    private var handle: FileHandle?

    /// The bytes at the range of the file.
    func read(offset: Int64, count: Int) throws -> Data {
        try handleLock.withLock {
            if handle == nil { handle = try FileHandle(forReadingFrom: url) }
            try handle!.seek(toOffset: UInt64(offset))
            let data = try handle!.read(upToCount: count) ?? Data()
            guard data.count == count else {
                throw AVError(.fileFormatNotRecognized, userInfo: [NSLocalizedDescriptionKey: "The file ends before the sample's data"])
            }
            return data
        }
    }

    func data(of i: Int) throws -> Data { try read(offset: samples[i].offset, count: samples[i].size) }

    deinit { try? handle?.close() }
}

/// A block buffer holding a copy of the bytes.
func _blockBuffer(_ data: Data) throws -> CMBlockBuffer {
    let block = try CMBlockBuffer(length: data.count)
    if !data.isEmpty { try data.withUnsafeBytes { try block.replaceDataBytes(with: $0) } }
    return block
}

// MARK: - Reading tables

enum _SampleTables {
    private static let lock = NSLock()
    nonisolated(unsafe) private static var cache: [String: (stamp: String, tables: [_SampleTable])] = [:]

    /// The tables of every track of the file, or nil when AndroidKit can't read its samples itself.
    static func tables(for url: URL) -> [_SampleTable]? {
        guard url.isFileURL else { return nil }
        let attributes = try? FileManager.default.attributesOfItem(atPath: url.path)
        let stamp = "\(attributes?[.size] ?? 0)-\((attributes?[.modificationDate] as? Date)?.timeIntervalSince1970 ?? 0)"
        if let hit = lock.withLock({ cache[url.path] }), hit.stamp == stamp { return hit.tables }
        guard let tables = read(url) else { return nil }
        lock.withLock { cache[url.path] = (stamp, tables) }
        return tables
    }

    static func table(for url: URL, trackID: CMPersistentTrackID) -> _SampleTable? {
        tables(for: url)?.first { $0.trackID == trackID }
    }

    static func forget(_ url: URL) { _ = lock.withLock { cache.removeValue(forKey: url.path) } }

    private static func read(_ url: URL) -> [_SampleTable]? {
        guard let handle = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? handle.close() }
        guard let head = try? handle.read(upToCount: 12), head.count >= 12 else { return nil }
        let magic = String(bytes: head[0..<4], encoding: .isoLatin1) ?? ""
        switch magic {
        case "RIFF", "RF64": return _SoundFile.riff(url, handle).map { [$0] }
        case "FORM": return _SoundFile.aiff(url, handle).map { [$0] }
        case "caff": return _SoundFile.caf(url, handle).map { [$0] }
        default: break
        }
        guard let (moov, brand) = _MP4Reader.findMoovAndBrand(handle) else { return nil }
        let quickTime = brand == "qt  " || brand.isEmpty
        var tables: [_SampleTable] = []
        var movieTimescale: Int64 = 600
        // iTunes' gapless entry: the first audio track without an edit list starts after its priming.
        var gaplessPriming = _MP4Reader.gapless(moov)?.priming
        var reader = _Bytes(moov)
        while let box = reader.nextBox() {
            if box.type == "mvhd" {
                var b = _Bytes(box.payload)
                let version = b.u8(); b.skip(3)
                b.skip(version == 1 ? 16 : 8)
                movieTimescale = Int64(max(b.u32(), 1))
            }
            guard box.type == "trak" else { continue }
            if let table = parseTrak(box.payload, url: url, quickTime: quickTime, movieTimescale: movieTimescale, gaplessPriming: gaplessPriming) {
                if table.mediaType == .audio, !table.isPCM, table.mediaTimeShift == gaplessPriming { gaplessPriming = nil }
                tables.append(table)
            }
        }
        return tables
    }

    // MARK: MP4 and QuickTime

    private static func parseTrak(_ data: Data, url: URL, quickTime: Bool, movieTimescale: Int64, gaplessPriming: Int64?) -> _SampleTable? {
        var trackID: Int32 = 0
        var mediaType = AVMediaType.video
        var timescale: Int32 = 600
        var stbl: Data?
        var firstEditMediaTime: Int64 = 0
        var emptyLead: Int64 = 0
        var hasEdits = false
        var reader = _Bytes(data)
        while let box = reader.nextBox() {
            switch box.type {
            case "tkhd":
                var b = _Bytes(box.payload)
                let version = b.u8(); b.skip(3)
                b.skip(version == 1 ? 16 : 8)
                trackID = Int32(bitPattern: b.u32())
            case "edts":
                var e = _Bytes(box.payload)
                while let elst = e.nextBox() {
                    guard elst.type == "elst" else { continue }
                    var b = _Bytes(elst.payload)
                    let version = b.u8(); b.skip(3)
                    let count = b.u32()
                    for _ in 0..<min(count, 64) {
                        let segment = version == 1 ? Int64(bitPattern: b.u64()) : Int64(b.u32())
                        let mediaTime = version == 1 ? Int64(bitPattern: b.u64()) : Int64(Int32(bitPattern: b.u32()))
                        b.skip(4)
                        hasEdits = true
                        if mediaTime == -1 { emptyLead += segment; continue }
                        firstEditMediaTime = mediaTime
                        break
                    }
                }
            case "mdia":
                var m = _Bytes(box.payload)
                while let child = m.nextBox() {
                    switch child.type {
                    case "mdhd":
                        var b = _Bytes(child.payload)
                        let version = b.u8(); b.skip(3)
                        b.skip(version == 1 ? 16 : 8)
                        let scale = b.u32()
                        timescale = Int32(clamping: scale == 0 ? 600 : scale)
                    case "hdlr":
                        var b = _Bytes(child.payload)
                        b.skip(8)
                        mediaType = AVMediaType(handler: b.fourCC())
                    case "minf":
                        var minf = _Bytes(child.payload)
                        while let s = minf.nextBox() {
                            if s.type == "stbl" { stbl = s.payload }
                        }
                    default: break
                    }
                }
            default: break
            }
        }
        guard trackID != 0, let stbl else { return nil }
        return parseStbl(stbl, url: url, trackID: trackID, mediaType: mediaType, timescale: timescale, quickTime: quickTime,
                         mediaTimeShift: !hasEdits && mediaType == .audio ? (gaplessPriming ?? 0)
                            : firstEditMediaTime - emptyLead * Int64(timescale) / movieTimescale)
    }

    private static func parseStbl(_ data: Data, url: URL, trackID: Int32, mediaType: AVMediaType, timescale: Int32, quickTime: Bool,
                                  mediaTimeShift: Int64) -> _SampleTable? {
        var formats: [CMFormatDescription] = []
        var sizes: [UInt32] = []
        var fixedSize: UInt32 = 0
        var sampleCount = 0
        var chunkOffsets: [Int64] = []
        var stsc: [(first: UInt32, perChunk: UInt32, description: UInt32)] = []
        var stts: [(count: UInt32, delta: UInt32)] = []
        var ctts: [(count: UInt32, offset: Int32)] = []
        var sync: Set<UInt32>?
        var sdtp: Data?
        var reader = _Bytes(data)
        while let box = reader.nextBox() {
            var b = _Bytes(box.payload)
            switch box.type {
            case "stsd":
                b.skip(4)
                let count = b.u32()
                for _ in 0..<count {
                    guard let entry = b.nextBox() else { break }
                    var header = Data()
                    header.append(contentsOf: withUnsafeBytes(of: UInt32(8 + entry.payload.count).bigEndian, Array.init))
                    header.append(contentsOf: withUnsafeBytes(of: entry.typeCode.bigEndian, Array.init))
                    let bytes = header + entry.payload
                    formats.append(formatDescription(bytes, type: entry.typeCode, mediaType: mediaType, quickTime: quickTime))
                }
            case "stsz":
                b.skip(4)
                fixedSize = b.u32()
                sampleCount = Int(b.u32())
                if fixedSize == 0 {
                    sizes.reserveCapacity(sampleCount)
                    for _ in 0..<sampleCount where b.remaining >= 4 { sizes.append(b.u32()) }
                }
            case "stz2":
                b.skip(7)
                let fieldSize = b.u8()
                sampleCount = Int(b.u32())
                var nibble: UInt8?
                for _ in 0..<sampleCount {
                    switch fieldSize {
                    case 4:
                        if let n = nibble { sizes.append(UInt32(n & 0xF)); nibble = nil } else { let v = b.u8(); sizes.append(UInt32(v >> 4)); nibble = v }
                    case 8: sizes.append(UInt32(b.u8()))
                    default: sizes.append(UInt32(b.u16()))
                    }
                }
            case "stco", "co64":
                b.skip(4)
                let count = b.u32()
                chunkOffsets.reserveCapacity(Int(count))
                for _ in 0..<count where b.remaining >= (box.type == "co64" ? 8 : 4) {
                    chunkOffsets.append(box.type == "co64" ? Int64(bitPattern: b.u64()) : Int64(b.u32()))
                }
            case "stsc":
                b.skip(4)
                let count = b.u32()
                for _ in 0..<count where b.remaining >= 12 { stsc.append((b.u32(), b.u32(), b.u32())) }
            case "stts":
                b.skip(4)
                let count = b.u32()
                for _ in 0..<count where b.remaining >= 8 { stts.append((b.u32(), b.u32())) }
            case "ctts":
                b.skip(4)
                let count = b.u32()
                for _ in 0..<count where b.remaining >= 8 { ctts.append((b.u32(), Int32(bitPattern: b.u32()))) }
            case "stss":
                b.skip(4)
                let count = b.u32()
                var set = Set<UInt32>()
                for _ in 0..<count where b.remaining >= 4 { set.insert(b.u32()) }
                sync = set
            case "sdtp":
                b.skip(4)
                sdtp = b.rest()
            default: break
            }
        }
        guard !formats.isEmpty else { return nil }
        let asbd = formats[0].audioStreamBasicDescription
        let pcm = asbd?.mFormatID == kAudioFormatLinearPCM
        let bytesPerFrame = Int(asbd?.mBytesPerFrame ?? 0)

        // Each sample's decode time and duration, from the time-to-sample runs.
        var samples: [_SampleTable.Sample] = []
        var chunks: [_SampleTable.Chunk] = []
        var times: [(Int64, Int64)] = []
        if !pcm {
            times.reserveCapacity(sampleCount)
            var t: Int64 = 0
            for run in stts {
                for _ in 0..<run.count where times.count < sampleCount { times.append((t, Int64(run.delta))); t += Int64(run.delta) }
            }
            while times.count < sampleCount { times.append((t, 0)) }
        }
        var offsets: [Int64] = []
        if !pcm && !ctts.isEmpty {
            offsets.reserveCapacity(sampleCount)
            for run in ctts { for _ in 0..<run.count where offsets.count < sampleCount { offsets.append(Int64(run.offset)) } }
        }
        // Chunks: each stsc run covers chunks from its first to the next run's first.
        var sampleIndex = 0
        var pcmTime: Int64 = 0
        let pcmDelta = Int64(stts.first?.delta ?? 1)
        for (chunkIndex, offset) in chunkOffsets.enumerated() {
            let number = UInt32(chunkIndex + 1)
            guard let run = stsc.last(where: { $0.first <= number }) else { break }
            let perChunk = Int(run.perChunk)
            let format = max(0, min(formats.count - 1, Int(run.description) - 1))
            if pcm {
                // Linear PCM counts frames (or, in older files, bytes of one frame each): one sample per chunk.
                let frames = perChunk
                let size = frames * max(bytesPerFrame, 1)
                chunks.append(.init(offset: offset, firstSample: samples.count, sampleCount: 1, format: format))
                samples.append(.init(offset: offset, size: size, decodeTime: pcmTime, duration: Int64(frames) * pcmDelta, format: format,
                                     chunk: chunkIndex, indexInChunk: 0, frames: frames))
                pcmTime += Int64(frames) * pcmDelta
                sampleIndex += frames
                continue
            }
            chunks.append(.init(offset: offset, firstSample: samples.count, sampleCount: min(perChunk, max(0, sampleCount - sampleIndex)), format: format))
            var position = offset
            for k in 0..<perChunk where sampleIndex < sampleCount {
                let size = Int(fixedSize != 0 ? fixedSize : (sampleIndex < sizes.count ? sizes[sampleIndex] : 0))
                var s = _SampleTable.Sample(offset: position, size: size, decodeTime: times[sampleIndex].0, duration: times[sampleIndex].1,
                                            format: format, chunk: chunkIndex, indexInChunk: k)
                if sampleIndex < offsets.count { s.compositionOffset = offsets[sampleIndex] }
                if let sync { s.isSync = sync.contains(UInt32(sampleIndex + 1)) }
                if let sdtp, sampleIndex < sdtp.count { s.dependency = sdtp[sdtp.startIndex + sampleIndex] }
                samples.append(s)
                position += Int64(size)
                sampleIndex += 1
            }
        }
        return _SampleTable(url: url, trackID: trackID, mediaType: mediaType, timescale: timescale, formats: formats, samples: samples,
                            chunks: chunks, mediaTimeShift: mediaTimeShift)
    }

    /// A sample entry's format description, through Core Media's sample description readers.
    static func formatDescription(_ bytes: Data, type: UInt32, mediaType: AVMediaType, quickTime: Bool) -> CMFormatDescription {
        var out: CMFormatDescription?
        let array = [UInt8](bytes)
        array.withUnsafeBufferPointer { p in
            guard let base = p.baseAddress else { return }
            switch mediaType {
            case .video:
                _ = CMVideoFormatDescriptionCreateFromBigEndianImageDescriptionData(
                    allocator: nil, bigEndianImageDescriptionData: base, size: p.count, stringEncoding: 0x0800_0100,
                    flavor: quickTime ? nil : .isoFamily, formatDescriptionOut: &out)
            case .audio:
                _ = CMAudioFormatDescriptionCreateFromBigEndianSoundDescriptionData(
                    allocator: nil, bigEndianSoundDescriptionData: base, size: p.count, flavor: quickTime ? nil : .isoFamily,
                    formatDescriptionOut: &out)
            case .metadata:
                _ = CMMetadataFormatDescriptionCreateFromBigEndianMetadataDescriptionData(
                    allocator: nil, bigEndianMetadataDescriptionData: base, size: p.count, flavor: nil,
                    formatDescriptionOut: &out)
            case .timecode:
                _ = CMTimeCodeFormatDescriptionCreateFromBigEndianTimeCodeDescriptionData(
                    allocator: nil, bigEndianTimeCodeDescriptionData: base, size: p.count, flavor: nil, formatDescriptionOut: &out)
            case .text, .subtitle:
                _ = CMTextFormatDescriptionCreateFromBigEndianTextDescriptionData(
                    allocator: nil, bigEndianTextDescriptionData: base, size: p.count, flavor: nil, mediaType: mediaType == .text ? kCMMediaType_Text : kCMMediaType_Subtitle,
                    formatDescriptionOut: &out)
            case .closedCaption:
                _ = CMClosedCaptionFormatDescriptionCreateFromBigEndianClosedCaptionDescriptionData(
                    allocator: nil, bigEndianClosedCaptionDescriptionData: base, size: p.count, flavor: nil, formatDescriptionOut: &out)
            default: break
            }
        }
        if let out { return out }
        let media = CMFormatDescription.MediaType(string: mediaType.rawValue)
        return (try? CMFormatDescription(mediaType: media, mediaSubType: CMFormatDescription.MediaSubType(rawValue: type)))
            ?? (try! CMFormatDescription(mediaType: .video, mediaSubType: CMFormatDescription.MediaSubType(rawValue: type)))
    }
}

// MARK: - Sound files

/// The sound data of WAVE, AIFF and CAF files of linear PCM, as one audio track.
enum _SoundFile {
    /// A sound file's description: one linear PCM audio track. Nil when the file isn't a WAVE, AIFF or CAF file of
    /// linear PCM.
    static func info(url: URL) -> _AssetInfo? {
        guard url.isFileURL, let handle = try? FileHandle(forReadingFrom: url) else { return nil }
        let head = (try? handle.read(upToCount: 4)) ?? Data()
        try? handle.close()
        guard ["RIFF", "RF64", "FORM", "caff"].contains(String(bytes: head, encoding: .isoLatin1) ?? ""),
              let table = _SampleTables.tables(for: url)?.first, let asbd = table.formats.first?.audioStreamBasicDescription else { return nil }
        var info = _AssetInfo()
        info.isLocal = true
        var track = _TrackInfo()
        track.trackID = 1
        track.mediaType = .audio
        track.codec = "lpcm"
        track.timescale = table.timescale
        let frames = table.samples.reduce(0) { $0 + $1.frames }
        let duration = CMTime(value: Int64(frames), timescale: table.timescale)
        track.timeRange = CMTimeRange(start: .zero, duration: duration)
        track.sampleRate = asbd.mSampleRate
        track.channelCount = Int(asbd.mChannelsPerFrame)
        track.volume = 1
        track.sampleCount = frames
        track.totalSampleDataLength = Int64(frames) * Int64(asbd.mBytesPerFrame)
        track.estimatedDataRate = Float(asbd.mSampleRate * Double(asbd.mBytesPerFrame) * 8)
        info.tracks = [track]
        info.duration = duration
        return info
    }

    /// Frames per sample of the table (reads come in runs this long).
    static let framesPerRun = 4096

    static func table(url: URL, asbd: AudioStreamBasicDescription, dataOffset: Int64, dataLength: Int64) -> _SampleTable? {
        var d = asbd
        guard d.mBytesPerFrame > 0, d.mSampleRate > 0 else { return nil }
        d.mFramesPerPacket = 1
        d.mBytesPerPacket = d.mBytesPerFrame
        guard let format = try? CMFormatDescription(audioStreamBasicDescription: d, layoutSize: 0, layout: nil, magicCookie: nil) else { return nil }
        let bytesPerFrame = Int64(d.mBytesPerFrame)
        let totalFrames = dataLength / bytesPerFrame
        var samples: [_SampleTable.Sample] = []
        var chunks: [_SampleTable.Chunk] = []
        var frame: Int64 = 0
        while frame < totalFrames {
            let n = Int(min(Int64(framesPerRun), totalFrames - frame))
            let offset = dataOffset + frame * bytesPerFrame
            chunks.append(.init(offset: offset, firstSample: samples.count, sampleCount: 1, format: 0))
            samples.append(.init(offset: offset, size: n * Int(bytesPerFrame), decodeTime: frame, duration: Int64(n), chunk: chunks.count - 1, frames: n))
            frame += Int64(n)
        }
        return _SampleTable(url: url, trackID: 1, mediaType: .audio, timescale: Int32(clamping: Int(d.mSampleRate.rounded())),
                            formats: [format], samples: samples, chunks: chunks)
    }

    static func pcm(rate: Double, channels: UInt32, bits: UInt32, float: Bool, bigEndian: Bool) -> AudioStreamBasicDescription {
        var flags: AudioFormatFlags = kAudioFormatFlagIsPacked
        flags |= float ? kAudioFormatFlagIsFloat : (bits > 8 ? kAudioFormatFlagIsSignedInteger : 0)
        if bigEndian && bits > 8 { flags |= kAudioFormatFlagIsBigEndian }
        let bytes = (bits + 7) / 8 * channels
        return AudioStreamBasicDescription(mSampleRate: rate, mFormatID: kAudioFormatLinearPCM, mFormatFlags: flags, mBytesPerPacket: bytes,
                                           mFramesPerPacket: 1, mBytesPerFrame: bytes, mChannelsPerFrame: channels, mBitsPerChannel: bits, mReserved: 0)
    }

    /// Walks the chunks after a file's header: calls `visit` with each chunk's type, payload offset and length.
    private static func chunks(_ handle: FileHandle, from start: UInt64, bigEndian: Bool, sizeBytes: Int = 4, align: Bool,
                               visit: (String, UInt64, UInt64) -> Bool) {
        var offset = start
        let end = (try? handle.seekToEnd()) ?? 0
        while offset + UInt64(4 + sizeBytes) <= end {
            guard (try? handle.seek(toOffset: offset)) != nil, let h = try? handle.read(upToCount: 4 + sizeBytes), h.count == 4 + sizeBytes else { return }
            let type = String(bytes: h[0..<4], encoding: .isoLatin1) ?? ""
            var size: UInt64 = 0
            for i in 0..<sizeBytes {
                let byte = UInt64(h[4 + (bigEndian ? i : sizeBytes - 1 - i)])
                size = size << 8 | byte
            }
            let payload = offset + UInt64(4 + sizeBytes)
            if sizeBytes == 8, size == UInt64.max { size = end - payload } // A CAF data chunk of unknown length runs to the end.
            if !visit(type, payload, min(size, end - payload)) { return }
            offset = payload + size + (align && size % 2 == 1 ? 1 : 0)
        }
    }

    private static func bytes(_ handle: FileHandle, _ offset: UInt64, _ count: Int) -> [UInt8] {
        guard (try? handle.seek(toOffset: offset)) != nil, let d = try? handle.read(upToCount: count) else { return [] }
        return [UInt8](d)
    }

    static func riff(_ url: URL, _ handle: FileHandle) -> _SampleTable? {
        var asbd: AudioStreamBasicDescription?
        var data: (UInt64, UInt64)?
        chunks(handle, from: 12, bigEndian: false, align: true) { type, offset, length in
            if type == "fmt " {
                let f = bytes(handle, offset, Int(min(length, 40)))
                guard f.count >= 16 else { return false }
                func le16(_ i: Int) -> UInt32 { UInt32(f[i]) | UInt32(f[i + 1]) << 8 }
                func le32(_ i: Int) -> UInt32 { le16(i) | le16(i + 2) << 16 }
                var tag = le16(0)
                if tag == 0xFFFE, f.count >= 26 { tag = le16(24) } // WAVE_FORMAT_EXTENSIBLE: the subformat's tag.
                guard tag == 1 || tag == 3 else { return false }
                asbd = pcm(rate: Double(le32(4)), channels: le16(2), bits: le16(14), float: tag == 3, bigEndian: false)
            } else if type == "data" {
                data = (offset, length)
                return false
            }
            return true
        }
        guard let asbd, let data else { return nil }
        return table(url: url, asbd: asbd, dataOffset: Int64(data.0), dataLength: Int64(data.1))
    }

    static func aiff(_ url: URL, _ handle: FileHandle) -> _SampleTable? {
        let form = bytes(handle, 8, 4)
        let kind = String(bytes: form, encoding: .isoLatin1) ?? ""
        guard kind == "AIFF" || kind == "AIFC" else { return nil }
        var asbd: AudioStreamBasicDescription?
        var data: (UInt64, UInt64)?
        chunks(handle, from: 12, bigEndian: true, align: true) { type, offset, length in
            if type == "COMM" {
                let c = bytes(handle, offset, Int(min(length, 26)))
                guard c.count >= 18 else { return false }
                let channels = UInt32(c[0]) << 8 | UInt32(c[1])
                let bits = UInt32(c[6]) << 8 | UInt32(c[7])
                let rate = extended80(Array(c[8..<18]))
                var float = false, big = true
                if kind == "AIFC", c.count >= 22 {
                    switch String(bytes: c[18..<22], encoding: .isoLatin1) ?? "" {
                    case "NONE", "twos": break
                    case "sowt": big = false
                    case "fl32", "FL32", "fl64", "FL64": float = true
                    default: return false
                    }
                }
                asbd = pcm(rate: rate, channels: channels, bits: bits, float: float, bigEndian: big)
            } else if type == "SSND" {
                let head = bytes(handle, offset, 4)
                let skip = head.count == 4 ? UInt64(head[0]) << 24 | UInt64(head[1]) << 16 | UInt64(head[2]) << 8 | UInt64(head[3]) : 0
                data = (offset + 8 + skip, length >= 8 + skip ? length - 8 - skip : 0)
            }
            return true
        }
        guard let asbd, let data else { return nil }
        return table(url: url, asbd: asbd, dataOffset: Int64(data.0), dataLength: Int64(data.1))
    }

    static func caf(_ url: URL, _ handle: FileHandle) -> _SampleTable? {
        var asbd: AudioStreamBasicDescription?
        var data: (UInt64, UInt64)?
        chunks(handle, from: 8, bigEndian: true, sizeBytes: 8, align: false) { type, offset, length in
            if type == "desc" {
                let d = bytes(handle, offset, 32)
                guard d.count == 32 else { return false }
                func be32(_ i: Int) -> UInt32 { UInt32(d[i]) << 24 | UInt32(d[i + 1]) << 16 | UInt32(d[i + 2]) << 8 | UInt32(d[i + 3]) }
                var raw: UInt64 = 0
                for i in 0..<8 { raw = raw << 8 | UInt64(d[i]) }
                guard be32(8) == kAudioFormatLinearPCM else { return false }
                let flags = be32(12)
                asbd = AudioStreamBasicDescription(mSampleRate: Double(bitPattern: raw), mFormatID: kAudioFormatLinearPCM,
                                                   mFormatFlags: flags | kAudioFormatFlagIsPacked, mBytesPerPacket: be32(16),
                                                   mFramesPerPacket: be32(20), mBytesPerFrame: be32(16), mChannelsPerFrame: be32(24),
                                                   mBitsPerChannel: be32(28), mReserved: 0)
                // CAF's flags say little-endian; big-endian is the default.
                if flags & 2 == 0 { asbd!.mFormatFlags |= kAudioFormatFlagIsBigEndian } else { asbd!.mFormatFlags &= ~UInt32(2) }
            } else if type == "data" {
                data = (offset + 4, length >= 4 ? length - 4 : 0) // The edit count comes first.
                return false
            }
            return true
        }
        guard var asbd, let data else { return nil }
        if asbd.mFormatFlags & kAudioFormatFlagIsFloat != 0 { asbd.mFormatFlags &= ~kAudioFormatFlagIsSignedInteger }
        else { asbd.mFormatFlags |= asbd.mBitsPerChannel > 8 ? kAudioFormatFlagIsSignedInteger : 0 }
        return table(url: url, asbd: asbd, dataOffset: Int64(data.0), dataLength: Int64(data.1))
    }

    /// An IEEE 754 80-bit extended number (AIFF's sample rate).
    static func extended80(_ b: [UInt8]) -> Double {
        guard b.count == 10 else { return 0 }
        let exponent = Int(UInt16(b[0] & 0x7F) << 8 | UInt16(b[1])) - 16383
        var mantissa: UInt64 = 0
        for i in 2..<10 { mantissa = mantissa << 8 | UInt64(b[i]) }
        let value = Double(mantissa) * pow(2, Double(exponent - 63))
        return b[0] & 0x80 != 0 ? -value : value
    }

    static func extended80(_ value: Double) -> [UInt8] {
        guard value > 0 else { return [UInt8](repeating: 0, count: 10) }
        let exponent = Int(floor(log2(value)))
        let mantissa = UInt64(value / pow(2, Double(exponent - 63)))
        let e = UInt16(exponent + 16383)
        var out: [UInt8] = [UInt8(e >> 8), UInt8(e & 0xFF)]
        for i in (0..<8).reversed() { out.append(UInt8(mantissa >> (UInt64(i) * 8) & 0xFF)) }
        return out
    }
}
