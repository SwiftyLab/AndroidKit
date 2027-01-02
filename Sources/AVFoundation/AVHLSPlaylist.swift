import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import CoreGraphics
import CoreMedia

/// An HTTP Live Streaming playlist (RFC 8216), parsed in Swift: a multivariant ("master") playlist's variants and
/// renditions, or a media playlist's segments.
struct _HLSPlaylist: Sendable {
    struct Variant: Sendable {
        var uri: URL
        var bandwidth: Double
        var averageBandwidth: Double?
        var codecs: [String] = []
        var resolution: CGSize?
        var frameRate: Double?
        var videoRange: String?
        var audioGroup: String?
        var subtitlesGroup: String?
        /// `REQ-VIDEO-LAYOUT`: `CH-STEREO`, `PROJ-EQUI` and the like.
        var videoLayout: String?
        var isIFrameOnly = false
    }

    struct Rendition: Sendable {
        var type: String
        var groupID: String
        var name: String
        var language: String?
        var associatedLanguage: String?
        var isDefault = false
        var autoselect = false
        var forced = false
        var characteristics: [String] = []
        var channels: String?
        var uri: URL?
    }

    struct Key: Sendable, Equatable {
        var method: String
        var uri: URL?
        var iv: Data?
        var format: String?
    }

    struct Segment: Sendable {
        var uri: URL
        var duration: Double
        var byteRange: (length: Int, offset: Int?)?
        var key: Key?
        var map: URL?
        var mapByteRange: (length: Int, offset: Int?)?
        var sequence: Int
    }

    var isMultivariant = false
    var variants: [Variant] = []
    var renditions: [Rendition] = []
    var segments: [Segment] = []
    var targetDuration: Double = 0
    var hasEndList = false
    var playlistType: String?

    var duration: Double { segments.reduce(0) { $0 + $1.duration } }

    /// Whether the data looks like a playlist (`#EXTM3U` first).
    static func isPlaylist(_ data: Data) -> Bool {
        let head = String(decoding: data.prefix(16), as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
        return head.hasPrefix("#EXTM3U") || head.hasPrefix("\u{FEFF}#EXTM3U")
    }

    static func isPlaylistURL(_ url: URL) -> Bool {
        let ext = url.pathExtension.lowercased()
        return ext == "m3u8" || ext == "m3u"
    }

    init() {}

    init?(data: Data, baseURL: URL) {
        guard Self.isPlaylist(data) else { return nil }
        let text = String(decoding: data, as: UTF8.self)
        var pendingVariant: Variant?
        var pendingDuration: Double?
        var pendingRange: (Int, Int?)?
        var key: Key?
        var map: URL?
        var mapRange: (Int, Int?)?
        var sequence = 0
        var lastRangeEnd = 0
        for raw in text.split(whereSeparator: \.isNewline) {
            let line = raw.trimmingCharacters(in: .whitespaces)
            if line.isEmpty { continue }
            if line.hasPrefix("#") {
                let (tag, value) = Self.split(line)
                switch tag {
                case "#EXT-X-STREAM-INF", "#EXT-X-I-FRAME-STREAM-INF":
                    isMultivariant = true
                    let a = Self.attributes(value)
                    var v = Variant(uri: baseURL, bandwidth: Double(a["BANDWIDTH"] ?? "") ?? 0)
                    v.averageBandwidth = a["AVERAGE-BANDWIDTH"].flatMap(Double.init)
                    v.codecs = (a["CODECS"] ?? "").split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
                    if let r = a["RESOLUTION"]?.lowercased().split(separator: "x"), r.count == 2, let w = Double(r[0]), let h = Double(r[1]) {
                        v.resolution = CGSize(width: w, height: h)
                    }
                    v.frameRate = a["FRAME-RATE"].flatMap(Double.init)
                    v.videoRange = a["VIDEO-RANGE"]
                    v.audioGroup = a["AUDIO"]
                    v.subtitlesGroup = a["SUBTITLES"]
                    v.videoLayout = a["REQ-VIDEO-LAYOUT"]
                    if tag == "#EXT-X-I-FRAME-STREAM-INF" {
                        v.isIFrameOnly = true
                        if let uri = a["URI"], let url = URL(string: uri, relativeTo: baseURL)?.absoluteURL { v.uri = url; variants.append(v) }
                    } else {
                        pendingVariant = v
                    }
                case "#EXT-X-MEDIA":
                    isMultivariant = true
                    let a = Self.attributes(value)
                    guard let type = a["TYPE"], let group = a["GROUP-ID"] else { continue }
                    var r = Rendition(type: type, groupID: group, name: a["NAME"] ?? "")
                    r.language = a["LANGUAGE"]
                    r.associatedLanguage = a["ASSOC-LANGUAGE"]
                    r.isDefault = a["DEFAULT"] == "YES"
                    r.autoselect = a["AUTOSELECT"] == "YES"
                    r.forced = a["FORCED"] == "YES"
                    r.characteristics = (a["CHARACTERISTICS"] ?? "").split(separator: ",").map(String.init)
                    r.channels = a["CHANNELS"]
                    r.uri = a["URI"].flatMap { URL(string: $0, relativeTo: baseURL)?.absoluteURL }
                    renditions.append(r)
                case "#EXTINF":
                    pendingDuration = Double(value.split(separator: ",").first.map(String.init)?.trimmingCharacters(in: .whitespaces) ?? "") ?? 0
                case "#EXT-X-BYTERANGE":
                    pendingRange = Self.byteRange(value)
                case "#EXT-X-TARGETDURATION":
                    targetDuration = Double(value) ?? 0
                case "#EXT-X-MEDIA-SEQUENCE":
                    sequence = Int(value) ?? 0
                case "#EXT-X-ENDLIST":
                    hasEndList = true
                case "#EXT-X-PLAYLIST-TYPE":
                    playlistType = value
                case "#EXT-X-KEY":
                    let a = Self.attributes(value)
                    let method = a["METHOD"] ?? "NONE"
                    key = method == "NONE" ? nil : Key(method: method, uri: a["URI"].flatMap { URL(string: $0, relativeTo: baseURL)?.absoluteURL },
                                                       iv: a["IV"].flatMap(Self.hex), format: a["KEYFORMAT"])
                case "#EXT-X-MAP":
                    let a = Self.attributes(value)
                    map = a["URI"].flatMap { URL(string: $0, relativeTo: baseURL)?.absoluteURL }
                    mapRange = a["BYTERANGE"].flatMap(Self.byteRange)
                default: break
                }
                continue
            }
            guard let url = URL(string: line, relativeTo: baseURL)?.absoluteURL else { continue }
            if var v = pendingVariant {
                v.uri = url
                variants.append(v)
                pendingVariant = nil
            } else if let duration = pendingDuration {
                var range: (length: Int, offset: Int?)?
                if let (length, offset) = pendingRange {
                    let start = offset ?? lastRangeEnd
                    range = (length, start)
                    lastRangeEnd = start + length
                }
                segments.append(Segment(uri: url, duration: duration, byteRange: range, key: key, map: map,
                                        mapByteRange: mapRange.map { (length: $0.0, offset: $0.1) }, sequence: sequence))
                sequence += 1
                pendingDuration = nil
                pendingRange = nil
            }
        }
    }

    private static func split(_ line: String) -> (String, String) {
        guard let colon = line.firstIndex(of: ":") else { return (line, "") }
        return (String(line[..<colon]), String(line[line.index(after: colon)...]))
    }

    /// An attribute list: `KEY=VALUE,KEY="quoted, value"`.
    static func attributes(_ text: String) -> [String: String] {
        var result: [String: String] = [:]
        var key = "", value = "", inKey = true, quoted = false
        func flush() {
            let k = key.trimmingCharacters(in: .whitespaces)
            if !k.isEmpty { result[k] = value }
            key = ""; value = ""; inKey = true
        }
        for c in text {
            if inKey {
                if c == "=" { inKey = false } else if c == "," { flush() } else { key.append(c) }
            } else if quoted {
                if c == "\"" { quoted = false } else { value.append(c) }
            } else if c == "\"" {
                quoted = true
            } else if c == "," {
                flush()
            } else {
                value.append(c)
            }
        }
        flush()
        return result
    }

    private static func byteRange(_ text: String) -> (Int, Int?)? {
        let parts = text.split(separator: "@")
        guard let length = parts.first.flatMap({ Int($0) }) else { return nil }
        return (length, parts.count > 1 ? Int(parts[1]) : nil)
    }

    private static func hex(_ text: String) -> Data? {
        var digits = text.lowercased()
        if digits.hasPrefix("0x") { digits.removeFirst(2) }
        guard digits.count % 2 == 0 else { return nil }
        var data = Data()
        var index = digits.startIndex
        while index < digits.endIndex {
            let next = digits.index(index, offsetBy: 2)
            guard let byte = UInt8(digits[index..<next], radix: 16) else { return nil }
            data.append(byte)
            index = next
        }
        return data
    }

    // MARK: Media selection

    private static func characteristic(_ type: String) -> AVMediaCharacteristic? {
        switch type {
        case "AUDIO": return .audible
        case "SUBTITLES", "CLOSED-CAPTIONS": return .legible
        case "VIDEO": return .visual
        default: return nil
        }
    }

    static func renditionKey(_ r: Rendition) -> String { "\(r.type)|\(r.groupID)|\(r.name)" }

    func option(for r: Rendition) -> AVMediaSelectionOption {
        let type: AVMediaType = r.type == "AUDIO" ? .audio : r.type == "VIDEO" ? .video : r.type == "CLOSED-CAPTIONS" ? .closedCaption : .subtitle
        var traits: [AVMediaCharacteristic] = Self.characteristic(r.type).map { [$0] } ?? []
        traits += r.characteristics.map(AVMediaCharacteristic.init(rawValue:))
        if r.forced { traits.append(.containsOnlyForcedSubtitles) }
        return AVMediaSelectionOption(mediaType: type, characteristics: traits, language: nil, extendedTag: r.language, name: r.name,
                                      rendition: Self.renditionKey(r))
    }

    /// The groups a multivariant playlist's renditions make: one per characteristic, of the renditions of the first
    /// group a variant names (renditions of one name share an option across groups).
    func selectionGroups() -> [AVMediaSelectionGroup] {
        var groups: [AVMediaSelectionGroup] = []
        for type in ["AUDIO", "SUBTITLES", "CLOSED-CAPTIONS", "VIDEO"] {
            guard let characteristic = Self.characteristic(type) else { continue }
            let named = variants.first { type == "AUDIO" ? $0.audioGroup != nil : type == "SUBTITLES" ? $0.subtitlesGroup != nil : false }
            let groupID = type == "AUDIO" ? named?.audioGroup : type == "SUBTITLES" ? named?.subtitlesGroup : nil
            let members = renditions.filter { $0.type == type && (groupID == nil || $0.groupID == groupID) }
            var seen = Set<String>()
            let unique = members.filter { seen.insert($0.name).inserted }
            guard !unique.isEmpty, !groups.contains(where: { $0._key.hasPrefix(characteristic.rawValue + "#") }) else { continue }
            let options = unique.map(option(for:))
            let defaultIndex = unique.firstIndex { $0.isDefault }
            groups.append(AVMediaSelectionGroup(options: options, defaultOption: defaultIndex.map { options[$0] } ?? (characteristic == .legible ? nil : options.first),
                                                allowsEmptySelection: characteristic == .legible, key: "\(characteristic.rawValue)#0"))
        }
        return groups
    }

    // MARK: Fetching

    static func fetch(_ url: URL, headers: [String: String], session: URLSession = .shared, range: (length: Int, offset: Int?)? = nil,
                      timeout: TimeInterval = 30) async throws -> (Data, URLResponse) {
        var request = URLRequest(url: url, timeoutInterval: timeout)
        for (k, v) in headers { request.setValue(v, forHTTPHeaderField: k) }
        if let range, let offset = range.offset { request.setValue("bytes=\(offset)-\(offset + range.length - 1)", forHTTPHeaderField: "Range") }
        if url.isFileURL {
            var data = try Data(contentsOf: url)
            if let range, let offset = range.offset, offset + range.length <= data.count { data = data.subdata(in: offset..<(offset + range.length)) }
            return (data, URLResponse(url: url, mimeType: nil, expectedContentLength: data.count, textEncodingName: nil))
        }
        let (data, response) = try await withCheckedThrowingContinuation { (c: CheckedContinuation<(Data, URLResponse), any Error>) in
            session.dataTask(with: request) { data, response, error in
                if let error { c.resume(throwing: error) } else { c.resume(returning: (data ?? Data(), response ?? URLResponse(url: url, mimeType: nil, expectedContentLength: 0, textEncodingName: nil))) }
            }.resume()
        }
        if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
            throw NSError(domain: NSURLErrorDomain, code: NSURLErrorBadServerResponse, userInfo: [
                NSLocalizedDescriptionKey: "The server answered \(http.statusCode) for \(url.absoluteString)", NSURLErrorFailingURLErrorKey: url,
            ])
        }
        return (data, response)
    }

    /// The multivariant playlist at a URL, or nil when it isn't one (a media playlist or another file).
    static func loadMultivariant(_ url: URL, headers: [String: String]) async -> _HLSPlaylist? {
        guard let (data, response) = try? await fetch(url, headers: headers, timeout: 15) else { return nil }
        let playlist = _HLSPlaylist(data: data, baseURL: response.url ?? url)
        return playlist?.isMultivariant == true ? playlist : nil
    }
}

// MARK: Assets of streams

extension AVAsset {
    /// The stream's multivariant playlist, once loaded: for `http(s)` assets whose URL names a playlist (`.m3u8`).
    func _streamPlaylist() -> _HLSPlaylist? {
        if let loaded = _playlist.value { return loaded }
        guard let url = _source, _HLSPlaylist.isPlaylistURL(url) else { return nil }
        // The deprecated synchronous API waits for it, as iOS's does.
        let semaphore = DispatchSemaphore(value: 0)
        nonisolated(unsafe) var result: _HLSPlaylist?
        Task.detached { [self] in
            await _loadStreamPlaylist()
            result = _playlist.value ?? nil
            semaphore.signal()
        }
        _ = semaphore.wait(timeout: .now() + 20)
        return result
    }

    func _loadStreamPlaylist() async {
        guard _playlist.value == nil, let url = _source, _HLSPlaylist.isPlaylistURL(url) else { return }
        let loaded = await _HLSPlaylist.loadMultivariant(url, headers: _headers)
        _playlist.value = .some(loaded)
    }
}

// MARK: Variants

/// One of a stream's variants: a version of the content at a bit rate, size and set of codecs, as its
/// multivariant playlist describes it (`EXT-X-STREAM-INF`).
open class AVAssetVariant: NSObject, @unchecked Sendable {
    let _variant: _HLSPlaylist.Variant
    let _renditions: [_HLSPlaylist.Rendition]
    let _playlist: _HLSPlaylist

    init(_ variant: _HLSPlaylist.Variant, playlist: _HLSPlaylist) {
        _variant = variant
        _playlist = playlist
        _renditions = playlist.renditions.filter { $0.type == "AUDIO" && $0.groupID == variant.audioGroup }
        super.init()
    }

    open var url: URL { _variant.uri }
    public var peakBitRate: Double? { _variant.bandwidth > 0 ? _variant.bandwidth : nil }
    public var averageBitRate: Double? { _variant.averageBandwidth }

    open var videoAttributes: VideoAttributes? {
        let video = _variant.codecs.filter(_HLSCodecs.isVideo)
        guard !video.isEmpty || _variant.resolution != nil else { return nil }
        return VideoAttributes(self)
    }

    open var audioAttributes: AudioAttributes? {
        let audio = _variant.codecs.filter(_HLSCodecs.isAudio)
        guard !audio.isEmpty || !_renditions.isEmpty else { return nil }
        return AudioAttributes(self)
    }

    open override var description: String { "<AVAssetVariant \(url.absoluteString) \(Int(_variant.bandwidth)) bps>" }

    open class VideoAttributes: NSObject, @unchecked Sendable {
        let _owner: AVAssetVariant
        init(_ owner: AVAssetVariant) {
            _owner = owner
            super.init()
        }

        /// SDR, PQ or HLG, from `VIDEO-RANGE`.
        open var videoRange: AVVideoRange {
            switch _owner._variant.videoRange?.uppercased() {
            case "PQ": return .pq
            case "HLG": return .hlg
            default: return .sdr
            }
        }

        public var codecTypes: [CMVideoCodecType] { _owner._variant.codecs.filter(_HLSCodecs.isVideo).map(_HLSCodecs.fourCC) }
        open var presentationSize: CGSize { _owner._variant.resolution ?? .zero }
        public var nominalFrameRate: Double? { _owner._variant.frameRate }
        /// Flat 2D video: playlists here describe no stereo or projected layouts.
        open var videoLayoutAttributes: [LayoutAttributes] { [] }

        open class LayoutAttributes: NSObject, @unchecked Sendable {
            open var stereoViewComponents: CMStereoViewComponents { [] }
            open var projectionType: CMProjectionType { .rectangular }
        }
    }

    open class AudioAttributes: NSObject, @unchecked Sendable {
        let _owner: AVAssetVariant
        init(_ owner: AVAssetVariant) {
            _owner = owner
            super.init()
        }

        public var formatIDs: [AudioFormatID] { _owner._variant.codecs.filter(_HLSCodecs.isAudio).map(_HLSCodecs.fourCC) }

        /// What the variant's rendition for an audio option carries: its channels (`CHANNELS`).
        open func renditionSpecificAttributes(for mediaSelectionOption: AVMediaSelectionOption) -> RenditionSpecificAttributes? {
            guard let rendition = _owner._renditions.first(where: { _HLSPlaylist.renditionKey($0) == mediaSelectionOption._rendition })
                    ?? _owner._renditions.first(where: { $0.name == mediaSelectionOption._name }) else { return nil }
            return RenditionSpecificAttributes(rendition)
        }

        open class RenditionSpecificAttributes: NSObject, @unchecked Sendable {
            let _channels: [String]
            init(_ rendition: _HLSPlaylist.Rendition) {
                _channels = (rendition.channels ?? "").split(separator: "/").map(String.init)
                super.init()
            }

            public var channelCount: Int? { _channels.first.flatMap { Int($0) } }
            open var isBinaural: Bool { _channels.dropFirst().first?.split(separator: ",").contains("BINAURAL") ?? false }
            open var isImmersive: Bool { _channels.dropFirst().first?.split(separator: ",").contains("JOC") ?? false }
            open var isDownmix: Bool { _channels.dropFirst().first?.split(separator: ",").contains("DOWNMIX") ?? false }
        }
    }
}

enum _HLSCodecs {
    static func isVideo(_ codec: String) -> Bool {
        ["avc1", "avc3", "hvc1", "hev1", "dvh1", "dvhe", "vp09", "av01", "mp4v"].contains(String(codec.prefix(4)).lowercased())
    }

    static func isAudio(_ codec: String) -> Bool {
        ["mp4a", "ac-3", "ec-3", "fla", "opus", "alac", "mp3"].contains { codec.lowercased().hasPrefix($0) }
    }

    /// The four-character code of an RFC 6381 codec string (`avc1.64001f` → `avc1`; `mp4a.40.2` → AAC).
    static func fourCC(_ codec: String) -> UInt32 {
        let lower = codec.lowercased()
        if lower.hasPrefix("mp4a.40") { return kAudioFormatMPEG4AAC }
        if lower.hasPrefix("mp4a.69") || lower.hasPrefix("mp4a.6b") { return kAudioFormatMPEGLayer3 }
        if lower.hasPrefix("ac-3") { return kAudioFormatAC3 }
        if lower.hasPrefix("ec-3") { return kAudioFormatEnhancedAC3 }
        if lower.hasPrefix("fla") { return kAudioFormatFLAC }
        if lower.hasPrefix("opus") { return kAudioFormatOpus }
        return _FourCC.value(String(codec.prefix(4)))
    }
}

/// Picks a stream's variants: wraps a predicate over `AVAssetVariant`s (a block predicate; Android's Foundation
/// doesn't parse predicate format strings) or names one variant.
open class AVAssetVariantQualifier: NSObject, NSCopying, @unchecked Sendable {
    let _predicate: NSPredicate?
    let _variant: AVAssetVariant?

    public init(predicate: NSPredicate) {
        _predicate = predicate
        _variant = nil
        super.init()
    }

    public init(variant: AVAssetVariant) {
        _predicate = nil
        _variant = variant
        super.init()
    }

    func _accepts(_ variant: AVAssetVariant) -> Bool {
        if let wanted = _variant { return wanted.url == variant.url }
        return _predicate?.evaluate(with: variant) ?? true
    }

    open func copy(with zone: NSZone? = nil) -> Any { self }

    private static func compare<T: Comparable>(_ value: T?, _ op: NSComparisonPredicate.Operator, _ target: T) -> Bool {
        guard let value else { return false }
        switch op {
        case .lessThan: return value < target
        case .lessThanOrEqualTo: return value <= target
        case .greaterThan: return value > target
        case .greaterThanOrEqualTo: return value >= target
        case .equalTo: return value == target
        case .notEqualTo: return value != target
        default: return false
        }
    }

    private static func predicate(_ test: @escaping @Sendable (AVAssetVariant) -> Bool) -> NSPredicate {
        NSPredicate { object, _ in (object as? AVAssetVariant).map(test) ?? false }
    }

    private static func rendition(_ v: AVAssetVariant, _ option: AVMediaSelectionOption?) -> AVAssetVariant.AudioAttributes.RenditionSpecificAttributes? {
        guard let audio = v.audioAttributes else { return nil }
        if let option { return audio.renditionSpecificAttributes(for: option) }
        return v._renditions.first.map(AVAssetVariant.AudioAttributes.RenditionSpecificAttributes.init)
    }

    open class func predicate(forChannelCount channelCount: Int, operatorType: NSComparisonPredicate.Operator) -> NSPredicate {
        predicate(forChannelCount: channelCount, mediaSelectionOption: nil, operatorType: operatorType)
    }

    open class func predicate(forChannelCount channelCount: Int, mediaSelectionOption: AVMediaSelectionOption?,
                              operatorType: NSComparisonPredicate.Operator) -> NSPredicate {
        nonisolated(unsafe) let option = mediaSelectionOption
        return predicate { compare(rendition($0, option)?.channelCount, operatorType, channelCount) }
    }

    open class func predicate(forBinauralAudio isBinauralAudio: Bool) -> NSPredicate { predicate(forBinauralAudio: isBinauralAudio, mediaSelectionOption: nil) }

    open class func predicate(forBinauralAudio isBinauralAudio: Bool, mediaSelectionOption: AVMediaSelectionOption?) -> NSPredicate {
        nonisolated(unsafe) let option = mediaSelectionOption
        return predicate { (rendition($0, option)?.isBinaural ?? false) == isBinauralAudio }
    }

    open class func predicate(forImmersiveAudio isImmersiveAudio: Bool) -> NSPredicate { predicate(forImmersiveAudio: isImmersiveAudio, mediaSelectionOption: nil) }

    open class func predicate(forImmersiveAudio isImmersiveAudio: Bool, mediaSelectionOption: AVMediaSelectionOption?) -> NSPredicate {
        nonisolated(unsafe) let option = mediaSelectionOption
        return predicate { (rendition($0, option)?.isImmersive ?? false) == isImmersiveAudio }
    }

    open class func predicate(forDownmixAudio isDownmixAudio: Bool) -> NSPredicate { predicate(forDownmixAudio: isDownmixAudio, mediaSelectionOption: nil) }

    open class func predicate(forDownmixAudio isDownmixAudio: Bool, mediaSelectionOption: AVMediaSelectionOption?) -> NSPredicate {
        nonisolated(unsafe) let option = mediaSelectionOption
        return predicate { (rendition($0, option)?.isDownmix ?? false) == isDownmixAudio }
    }

    open class func predicate(forPresentationWidth width: CGFloat, operatorType: NSComparisonPredicate.Operator) -> NSPredicate {
        predicate { compare($0.videoAttributes?.presentationSize.width, operatorType, width) }
    }

    open class func predicate(forPresentationHeight height: CGFloat, operatorType: NSComparisonPredicate.Operator) -> NSPredicate {
        predicate { compare($0.videoAttributes?.presentationSize.height, operatorType, height) }
    }

    /// Playlists don't give audio sample rates, so these match no variant.
    open class func predicate(forAudioSampleRate sampleRate: Double, operatorType: NSComparisonPredicate.Operator) -> NSPredicate {
        predicate { _ in false }
    }

    open class func predicate(forAudioSampleRate sampleRate: Double, mediaSelectionOption: AVMediaSelectionOption?,
                              operatorType: NSComparisonPredicate.Operator) -> NSPredicate {
        predicate { _ in false }
    }
}

extension AVURLAsset {
    /// The stream's variants (empty for a file, or a stream with a single media playlist).
    @available(*, deprecated, message: "Use load(.variants) instead")
    public var variants: [AVAssetVariant] { _variants() }

    func _variants() -> [AVAssetVariant] {
        guard let playlist = _streamPlaylist() else { return [] }
        return playlist.variants.filter { !$0.isIFrameOnly }.map { AVAssetVariant($0, playlist: playlist) }
    }
}

extension AVPartialAsyncProperty where Root: AVURLAsset {
    public static var variants: AVAsyncProperty<Root, [AVAssetVariant]> {
        AVAsyncProperty(key: "variants") { asset in
            await asset._loadStreamPlaylist()
            return asset._variants()
        }
    }
}

/// Which special playback configurations an asset's video needs: stereo or projected (non-rectilinear) video, as
/// a stream's variants declare it (`REQ-VIDEO-LAYOUT`). Files report none.
open class AVAssetPlaybackAssistant: NSObject, @unchecked Sendable {
    let _asset: AVAsset

    public init(asset: AVAsset) {
        _asset = asset
        super.init()
    }

    open func loadPlaybackConfigurationOptions(completionHandler: @escaping @Sendable ([AVAssetPlaybackConfigurationOption]) -> Void) {
        Task.detached { [self] in completionHandler(await playbackConfigurationOptions) }
    }

    open var playbackConfigurationOptions: [AVAssetPlaybackConfigurationOption] {
        get async {
            await _asset._loadStreamPlaylist()
            guard let playlist = _asset._playlist.value ?? nil else { return [] }
            var options: [AVAssetPlaybackConfigurationOption] = []
            for variant in playlist.variants {
                for part in (variant.videoLayout ?? "").split(separator: ",").map({ $0.trimmingCharacters(in: .whitespaces).uppercased() }) {
                    let option: AVAssetPlaybackConfigurationOption? = part.hasPrefix("CH-STEREO") ? .stereoVideo
                        : (part.hasPrefix("PROJ-") && part != "PROJ-RECT") ? .nonRectilinearProjection : nil
                    if let option, !options.contains(option) { options.append(option) }
                }
            }
            return options
        }
    }
}
