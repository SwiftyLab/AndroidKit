import Foundation
import CoreGraphics
import CoreMedia
import UIKitPlatform

/// What an asset's container says: AVFoundation reads it from MP4 and QuickTime files itself, and asks the
/// platform (Android's `MediaExtractor` and `MediaMetadataRetriever`) for everything else.
struct _AssetInfo: @unchecked Sendable {
    var duration: CMTime = .indefinite
    var preferredRate: Float = 1
    var preferredVolume: Float = 1
    var preferredTransform: CGAffineTransform = .identity
    var tracks: [_TrackInfo] = []
    var metadata: [AVMetadataItem] = []
    var creationDate: Date?
    /// A local file, whose samples AndroidKit can read.
    var isLocal = false
    var isPlayable = true
    var canContainFragments = false

    var metadataFormats: [AVMetadataFormat] { Self.formats(of: metadata) }

    static func formats(of items: [AVMetadataItem]) -> [AVMetadataFormat] {
        var seen: [AVMetadataFormat] = []
        for item in items {
            let format = item._format
            if !seen.contains(format) { seen.append(format) }
        }
        return seen
    }

    /// A BCP 47 tag for an ISO 639-2 code, where there's a shorter form.
    static func languageTag(_ code: String) -> String {
        let twoLetter = Locale(identifier: code).language.languageCode?.identifier
        return twoLetter ?? code
    }

    /// The description the platform gave, as AVFoundation reports it.
    init(_ description: MediaDescription, isLocal: Bool) {
        self.isLocal = isLocal
        let seconds = description.durationSeconds
        duration = seconds.isFinite && seconds >= 0 ? CMTime(seconds: seconds, preferredTimescale: 1000) : .indefinite
        for t in description.tracks {
            var track = _TrackInfo()
            track.trackID = Int32(clamping: t.id)
            let mime = t.mimeType.lowercased()
            if mime.hasPrefix("video/") {
                track.mediaType = .video
            } else if mime.hasPrefix("audio/") {
                track.mediaType = .audio
            } else if mime.hasPrefix("text/") || mime.contains("subrip") || mime.contains("ttml") {
                track.mediaType = mime.contains("cea-608") || mime.contains("cea-708") ? .closedCaption : .subtitle
            } else if mime.contains("metadata") || mime.contains("id3") {
                track.mediaType = .metadata
            } else {
                track.mediaType = AVMediaType(rawValue: mime)
            }
            track.codec = Self.fourCC(forMIME: mime)
            track.timescale = track.mediaType == .audio && t.sampleRate > 0 ? Int32(clamping: t.sampleRate) : 600
            let trackSeconds = t.durationSeconds > 0 ? t.durationSeconds : seconds
            if trackSeconds.isFinite && trackSeconds > 0 {
                track.timeRange = CMTimeRange(start: .zero, duration: CMTime(seconds: trackSeconds, preferredTimescale: track.timescale))
            }
            track.naturalSize = CGSize(width: t.width, height: t.height)
            if track.mediaType == .video, description.rotation % 360 != 0 {
                track.preferredTransform = Self.rotation(description.rotation, size: track.naturalSize)
            }
            track.nominalFrameRate = Float(t.frameRate)
            if t.frameRate > 0 { track.minFrameDuration = CMTime(seconds: 1 / t.frameRate, preferredTimescale: 600) }
            track.estimatedDataRate = Float(t.bitRate)
            if t.bitRate > 0, trackSeconds.isFinite, trackSeconds > 0 { track.totalSampleDataLength = Int64(Double(t.bitRate) / 8 * trackSeconds) }
            if let language = t.language, !language.isEmpty, language != "und" {
                track.languageCode = language
                track.extendedLanguageTag = Self.languageTag(language)
            }
            track.volume = track.mediaType == .audio ? 1 : 0
            track.sampleRate = Double(t.sampleRate)
            track.channelCount = t.channelCount
            tracks.append(track)
        }
        let commonKeys: [(String, AVMetadataKey)] = [
            ("title", .commonKeyTitle), ("artist", .commonKeyArtist), ("album", .commonKeyAlbumName), ("author", .commonKeyAuthor),
            ("composer", .commonKeyCreator), ("writer", .commonKeyAuthor), ("genre", .commonKeyType), ("date", .commonKeyCreationDate),
            ("location", .commonKeyLocation), ("comment", .commonKeyDescription), ("albumartist", .commonKeyContributor),
        ]
        for (tag, key) in commonKeys {
            guard let value = description.tags[tag], !value.isEmpty else { continue }
            metadata.append(AVMetadataItem(_common: key, value: value as NSString))
        }
        if let artwork = description.artwork {
            metadata.append(AVMetadataItem(_common: .commonKeyArtwork, value: artwork as NSData))
        }
    }

    init() {}

    /// The transform that shows a video stored `size` big rotated clockwise by the degrees.
    static func rotation(_ degrees: Int, size: CGSize) -> CGAffineTransform {
        switch ((degrees % 360) + 360) % 360 {
        case 90: return CGAffineTransform(a: 0, b: 1, c: -1, d: 0, tx: size.height, ty: 0)
        case 180: return CGAffineTransform(a: -1, b: 0, c: 0, d: -1, tx: size.width, ty: size.height)
        case 270: return CGAffineTransform(a: 0, b: -1, c: 1, d: 0, tx: 0, ty: size.width)
        default: return .identity
        }
    }

    static func fourCC(forMIME mime: String) -> String? {
        switch mime {
        case "video/avc": return "avc1"
        case "video/hevc": return "hvc1"
        case "video/mp4v-es": return "mp4v"
        case "video/3gpp": return "s263"
        case "video/x-vnd.on2.vp8": return "vp08"
        case "video/x-vnd.on2.vp9": return "vp09"
        case "video/av01": return "av01"
        case "audio/mp4a-latm": return "mp4a"
        case "audio/mpeg": return ".mp3"
        case "audio/opus": return "Opus"
        case "audio/flac": return "fLaC"
        case "audio/ac3": return "ac-3"
        case "audio/eac3": return "ec-3"
        case "audio/3gpp": return "samr"
        case "audio/raw": return "lpcm"
        default: return nil
        }
    }
}

/// A track's description.
struct _TrackInfo: @unchecked Sendable {
    var trackID: Int32 = 0
    var mediaType: AVMediaType = .video
    var codec: String?
    var isEnabled = true
    var timescale: Int32 = 600
    var timeRange: CMTimeRange = CMTimeRange(start: .zero, duration: .zero)
    /// Where the track's media starts playing (an edit list's media time, or gapless audio's priming); invalid when
    /// the media plays from its start.
    var mediaStart: CMTime = .invalid
    var naturalSize: CGSize = .zero
    var preferredTransform: CGAffineTransform = .identity
    var volume: Float = 0
    var nominalFrameRate: Float = 0
    var minFrameDuration: CMTime = .invalid
    var estimatedDataRate: Float = 0
    var totalSampleDataLength: Int64 = 0
    var sampleCount = 0
    var languageCode: String?
    var extendedLanguageTag: String?
    var requiresFrameReordering = false
    var sampleRate: Double = 0
    var channelCount = 0
    var metadata: [AVMetadataItem] = []
    var associations: [AVAssetTrack.AssociationType: [Int32]] = [:]
    /// The track header's alternate group: tracks of one non-zero group are alternatives to each other.
    var alternateGroup: Int16 = 0

    /// Android decodes the common codecs; a track of an unknown one isn't decodable.
    var isDecodable: Bool {
        switch mediaType {
        case .video, .audio: return codec.map { !["aprn", "aprh", "apch", "apcn", "apcs", "apco", "ap4h", "ap4x"].contains($0) } ?? true
        default: return true
        }
    }

    var characteristics: [AVMediaCharacteristic] {
        switch mediaType {
        case .video: return [.visual, .frameBased]
        case .audio: return [.audible]
        case .subtitle, .closedCaption, .text: return [.legible]
        default: return []
        }
    }
}

// MARK: Loading

/// Reads assets' descriptions off the main thread, once per asset.
enum _AssetLoader {
    static let queue = DispatchQueue(label: "AVFoundation.AssetLoading", qos: .userInitiated, attributes: .concurrent)

    private static let lock = NSLock()
    nonisolated(unsafe) private static var lastServices: (any MediaAssetServices)?

    /// The platform's media inspection. The platform's services are made on the main thread, so a worker gets the
    /// ones the main thread last found (assets look them up when they're made there).
    static func services() -> (any MediaAssetServices)? {
        if let override = MediaAssetServicesOverride.assets { return override }
        if MediaPlatform.isMainQueue {
            let found = MediaPlatform.assets
            lock.withLock { lastServices = found }
            return found
        }
        return lock.withLock { lastServices }
    }

    /// Reads the media at the URL: MP4 and QuickTime files in Swift, anything else through the platform.
    static func describe(url: URL, headers: [String: String]) -> Result<_AssetInfo, NSError> {
        if url.isFileURL {
            guard FileManager.default.fileExists(atPath: url.path) else {
                return .failure(NSError(domain: NSURLErrorDomain, code: NSURLErrorFileDoesNotExist, userInfo: [
                    NSLocalizedDescriptionKey: "The file doesn't exist", NSURLErrorFailingURLErrorKey: url,
                ]))
            }
            if let info = _MP4Reader.read(url: url) { return .success(info) }
            if let info = _SoundFile.info(url: url) { return .success(info) }
        }
        let services = Self.services()
        if let services, let description = services.describe(url: url.absoluteString, headers: headers) {
            return .success(_AssetInfo(description, isLocal: url.isFileURL || url.scheme == "content"))
        }
        let reason = services == nil
            ? "AndroidKit reads MP4 and QuickTime files itself; other media needs Android's media classes (the AssetBridge helper)"
            : "Android couldn't read the media"
        return .failure(AVError(.fileFormatNotRecognized, userInfo: [NSLocalizedDescriptionKey: "The media couldn't be read",
                                                                    NSLocalizedFailureReasonErrorKey: reason]) as NSError)
    }
}
