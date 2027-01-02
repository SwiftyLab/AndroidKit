// What AVFoundation's assets read from the platform: a media file's tracks and tags, a video frame, and copying
// samples into a new file. On Android, AndroidKit's `AssetBridge` Java helper does them with `MediaExtractor`,
// `MediaMetadataRetriever` and `MediaMuxer` (AndroidJNIServices' `JNIMediaAssets`); without it, or in tests, the
// assets only know what AVFoundation reads itself from MP4 and QuickTime files.

import Foundation

/// A media file's description, as the platform reads it.
public struct MediaDescription: Equatable, Sendable {
    public struct Track: Equatable, Sendable {
        /// The track's number in the file, from 1.
        public var id: Int
        /// Its MIME type: `video/avc`, `audio/mp4a-latm`, `text/vtt`, ...
        public var mimeType: String
        public var durationSeconds: Double
        public var width: Int
        public var height: Int
        public var frameRate: Double
        /// Bits per second; 0 when unknown.
        public var bitRate: Int
        /// ISO 639-2 code, or nil.
        public var language: String?
        public var sampleRate: Int
        public var channelCount: Int

        public init(id: Int, mimeType: String, durationSeconds: Double = 0, width: Int = 0, height: Int = 0, frameRate: Double = 0,
                    bitRate: Int = 0, language: String? = nil, sampleRate: Int = 0, channelCount: Int = 0) {
            self.id = id
            self.mimeType = mimeType
            self.durationSeconds = durationSeconds
            self.width = width
            self.height = height
            self.frameRate = frameRate
            self.bitRate = bitRate
            self.language = language
            self.sampleRate = sampleRate
            self.channelCount = channelCount
        }
    }

    /// NaN when unknown (a live stream).
    public var durationSeconds: Double
    public var tracks: [Track]
    /// Clockwise degrees the video is shown rotated by.
    public var rotation: Int
    /// Text tags by `MediaMetadataRetriever`'s names: `title`, `artist`, `album`, `albumartist`, `author`, `composer`,
    /// `writer`, `genre`, `date`, `year`, `location`, `comment`.
    public var tags: [String: String]
    /// The embedded cover picture, encoded (JPEG or PNG).
    public var artwork: Data?

    public init(durationSeconds: Double, tracks: [Track] = [], rotation: Int = 0, tags: [String: String] = [:], artwork: Data? = nil) {
        self.durationSeconds = durationSeconds
        self.tracks = tracks
        self.rotation = rotation
        self.tags = tags
        self.artwork = artwork
    }
}

/// How a frame is picked for a requested time.
public enum MediaFrameOption: Int32, Sendable {
    /// The sync frame at or before the time.
    case previousSync = 0
    /// The sync frame at or after it.
    case nextSync = 1
    /// The sync frame nearest it.
    case closestSync = 2
    /// The frame nearest it, decoding from the sync frame before.
    case closest = 3
}

/// A container `remux` writes.
public enum MediaContainer: Int32, Sendable {
    case mpeg4 = 0
    case webm = 1
    case threeGPP = 2
}

/// The platform's media inspection. Every method blocks the calling thread, which may be any thread but should not
/// be the main one.
public protocol MediaAssetServices: AnyObject {
    /// The media at a URL (`file`, `content`, `http(s)`), or nil when it can't be read.
    func describe(url: String, headers: [String: String]) -> MediaDescription?
    /// Writes the video's frame for the time as a PNG at `path`, scaled down to fit `maxWidth` × `maxHeight` when they
    /// aren't 0. Returns the frame's time in seconds, or nil when there's none.
    func frame(url: String, headers: [String: String], seconds: Double, option: MediaFrameOption, maxWidth: Int, maxHeight: Int,
               to path: String) -> Double?
    /// Copies the samples between the times (seconds; an end of infinity is the end) of the chosen tracks into a new
    /// file, without re-encoding. Nil when it worked, else why it didn't. `token` names the copy for
    /// `remuxProgress(token:)` and `cancelRemux(token:)`, which other threads call while it runs.
    func remux(source: String, headers: [String: String], destination: String, container: MediaContainer, start: Double, end: Double,
               audio: Bool, video: Bool, token: Int64) -> String?
    /// How far the copy is, 0...1.
    func remuxProgress(token: Int64) -> Double
    /// Stops the copy, which then returns "cancelled".
    func cancelRemux(token: Int64)
}

/// A platform with media inspection. `NDKPlatform` adopts it.
public protocol MediaAssetServicesProviding: AnyObject {
    var mediaAssetServices: (any MediaAssetServices)? { get }
}

/// Media inspection that takes precedence over the platform's, e.g. fakes in tests.
public enum MediaAssetServicesOverride {
    nonisolated(unsafe) public static var assets: (any MediaAssetServices)?
}

extension MediaPlatform {
    /// The media inspection to use, if any.
    public static var assets: (any MediaAssetServices)? {
        MediaAssetServicesOverride.assets ?? (Platforms.current as? any MediaAssetServicesProviding)?.mediaAssetServices
    }
}
