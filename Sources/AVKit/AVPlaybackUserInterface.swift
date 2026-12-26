import Foundation
import UIKit
import AVFoundation
import Observation
import UniformTypeIdentifiers

// The values and protocols a custom playback source describes itself with to a player interface: its state,
// timeline, segments, volume and metadata. They're plain values and protocols, the same on Android.

/// What a playback source is doing besides playing at its rate.
public enum AVPlaybackUserInterfacePlaybackState: Int, @unchecked Sendable {
    case normal = 0
    case scanning = 1
    case scrubbing = 2
}

/// How the timeline can be moved through.
public struct AVPlaybackUserInterfaceSeekCapabilities: OptionSet, Hashable, Sendable {
    public let rawValue: UInt
    public init(rawValue: UInt) { self.rawValue = rawValue }
    public static var scanForward: AVPlaybackUserInterfaceSeekCapabilities { AVPlaybackUserInterfaceSeekCapabilities(rawValue: 1 << 0) }
    public static var scanBackward: AVPlaybackUserInterfaceSeekCapabilities { AVPlaybackUserInterfaceSeekCapabilities(rawValue: 1 << 1) }
    public static var seek: AVPlaybackUserInterfaceSeekCapabilities { AVPlaybackUserInterfaceSeekCapabilities(rawValue: 1 << 2) }
}

/// What a part of the timeline holds.
public enum AVPlaybackUserInterfaceTimelineSegmentType: Int, @unchecked Sendable {
    case primary = 0
    case advertisement = 1
    case bonus = 2
    case credits = 3
    case intro = 4
    case recap = 5
    case trailer = 6
    case other = 7
}

/// A part of the timeline: its range, what it is, and whether it's marked or must be watched through.
open class AVPlaybackUserInterfaceTimelineSegment: NSObject, NSCopying, @unchecked Sendable {
    public let timeRange: CMTimeRange
    public let segmentType: AVPlaybackUserInterfaceTimelineSegmentType
    public let isMarked: Bool
    public let requiresLinearPlayback: Bool
    public let identifier: String?

    public init(timeRange: CMTimeRange, segmentType: AVPlaybackUserInterfaceTimelineSegmentType, marked: Bool,
                requiresLinearPlayback: Bool, identifier: String?) {
        self.timeRange = timeRange
        self.segmentType = segmentType
        isMarked = marked
        self.requiresLinearPlayback = requiresLinearPlayback
        self.identifier = identifier
        super.init()
    }

    open func copy(with zone: NSZone? = nil) -> Any { self }

    open override func isEqual(_ object: Any?) -> Bool {
        guard let other = object as? AVPlaybackUserInterfaceTimelineSegment else { return false }
        return timeRange == other.timeRange && segmentType == other.segmentType && isMarked == other.isMarked
            && requiresLinearPlayback == other.requiresLinearPlayback && identifier == other.identifier
    }

    open override var hash: Int { timeRange.hashValue ^ segmentType.rawValue }
}

/// Where playback is: its position at a host time, and the rate it moves at from there.
open class AVPlaybackUserInterfacePlaybackPosition: NSObject, NSCopying, @unchecked Sendable {
    public let position: CMTime
    public let hostTime: CMTime
    public let rate: Float

    public init(position: CMTime, hostTime: CMTime, rate: Float) {
        self.position = position
        self.hostTime = hostTime
        self.rate = rate
        super.init()
    }

    open func copy(with zone: NSZone? = nil) -> Any { self }

    open override func isEqual(_ object: Any?) -> Bool {
        guard let other = object as? AVPlaybackUserInterfacePlaybackPosition else { return false }
        return position == other.position && hostTime == other.hostTime && rate == other.rate
    }

    open override var hash: Int { position.hashValue ^ rate.hashValue }
}

/// A picture for the content (a poster, say).
open class AVPlaybackUserInterfaceContentArtwork: NSObject, NSCopying, @unchecked Sendable {
    public let size: CGSize

    init(size: CGSize) {
        self.size = size
        super.init()
    }

    /// Artwork loaded from a URL.
    open class func artwork(url: URL, contentType type: UTType, size: CGSize) -> AVPlaybackUserInterfaceContentURLArtwork {
        AVPlaybackUserInterfaceContentURLArtwork(url: url, contentType: type, size: size)
    }

    open func copy(with zone: NSZone? = nil) -> Any { self }

    open override func isEqual(_ object: Any?) -> Bool {
        guard let other = object as? AVPlaybackUserInterfaceContentArtwork, type(of: other) == type(of: self) else { return false }
        return size == other.size
    }

    open override var hash: Int { size.width.hashValue ^ size.height.hashValue }
}

/// Artwork at a URL, of a content type.
open class AVPlaybackUserInterfaceContentURLArtwork: AVPlaybackUserInterfaceContentArtwork, @unchecked Sendable {
    public let url: URL
    public let contentType: UTType

    init(url: URL, contentType: UTType, size: CGSize) {
        self.url = url
        self.contentType = contentType
        super.init(size: size)
    }

    open override func isEqual(_ object: Any?) -> Bool {
        guard super.isEqual(object), let other = object as? AVPlaybackUserInterfaceContentURLArtwork else { return false }
        return url == other.url && contentType == other.contentType
    }

    open override var hash: Int { url.hashValue }
}

/// What the content is: its title, subtitle, artwork and video size.
public struct AVPlaybackUserInterfaceContentMetadata: Sendable, Hashable {
    public struct VideoProperties: Sendable, Hashable {
        public var presentationSize: CGSize

        public init(presentationSize: CGSize) { self.presentationSize = presentationSize }

        public static func == (a: AVPlaybackUserInterfaceContentMetadata.VideoProperties, b: AVPlaybackUserInterfaceContentMetadata.VideoProperties) -> Bool {
            a.presentationSize == b.presentationSize
        }

        public func hash(into hasher: inout Hasher) {
            hasher.combine(presentationSize.width)
            hasher.combine(presentationSize.height)
        }
    }

    public var videoProperties: AVPlaybackUserInterfaceContentMetadata.VideoProperties?
    public var title: String?
    public var subtitle: String?
    public var artworkRepresentations: [AVPlaybackUserInterfaceContentArtwork]

    public init(videoProperties: AVPlaybackUserInterfaceContentMetadata.VideoProperties? = nil, title: String? = nil,
                subtitle: String? = nil, artworkRepresentations: [AVPlaybackUserInterfaceContentArtwork] = []) {
        self.videoProperties = videoProperties
        self.title = title
        self.subtitle = subtitle
        self.artworkRepresentations = artworkRepresentations
    }

    public static func == (a: AVPlaybackUserInterfaceContentMetadata, b: AVPlaybackUserInterfaceContentMetadata) -> Bool {
        a.videoProperties == b.videoProperties && a.title == b.title && a.subtitle == b.subtitle
            && a.artworkRepresentations == b.artworkRepresentations
    }

    public func hash(into hasher: inout Hasher) {
        hasher.combine(videoProperties)
        hasher.combine(title)
        hasher.combine(subtitle)
        hasher.combine(artworkRepresentations)
    }
}

/// A source's playback: whether it's ready, playing or buffering, and its speeds.
@MainActor public protocol AVPlaybackUserInterfacePlaybackControllable: AnyObject, Observable {
    var isReady: Bool { get }
    var isPlaying: Bool { get set }
    var isBuffering: Bool { get }
    var playbackSpeed: Float { get set }
    var scanSpeed: Float { get set }
    var state: AVPlaybackUserInterfacePlaybackState { get set }
    var supportedSeekCapabilities: AVPlaybackUserInterfaceSeekCapabilities { get }
    var containsLiveStreamingContent: Bool { get }
    var error: (any Error)? { get }
}

/// A source's timeline: its range, position, segments and seeking.
@MainActor public protocol AVPlaybackUserInterfaceTimeControllable: AnyObject, Observable {
    var timeRange: CMTimeRange { get }
    var playbackPosition: AVPlaybackUserInterfacePlaybackPosition { get }
    func seek(to position: CMTime, tolerance: CMTime)
    var segments: [AVPlaybackUserInterfaceTimelineSegment] { get }
    var currentSegment: AVPlaybackUserInterfaceTimelineSegment { get }
    var seekableTimeRanges: [CMTimeRange]? { get }
}

/// A source's sound.
@MainActor public protocol AVPlaybackUserInterfaceVolumeControllable: AnyObject, Observable {
    var hasAudio: Bool { get }
    var isMuted: Bool { get set }
    var volume: Float { get set }
}

/// A source's description of its content.
@MainActor public protocol AVPlaybackUserInterfaceMetadataProviding: AnyObject, Observable {
    var metadata: AVPlaybackUserInterfaceContentMetadata { get }
}

/// A source's audio, audio description and subtitle options, and the ones selected.
@MainActor public protocol AVPlaybackUserInterfaceMediaSelectionControllable: AnyObject, Observable {
    var audioOptions: [AVPlaybackUserInterfaceMediaSelectionOption] { get }
    var currentAudioOption: AVPlaybackUserInterfaceMediaSelectionOption? { get set }
    var audioDescriptionOptions: [AVPlaybackUserInterfaceMediaSelectionOption] { get }
    var currentAudioDescriptionOption: AVPlaybackUserInterfaceMediaSelectionOption? { get set }
    var legibleOptions: [AVPlaybackUserInterfaceMediaSelectionOption] { get }
    var currentLegibleOption: AVPlaybackUserInterfaceMediaSelectionOption? { get set }
}

/// An audio or subtitle option a source offers: its name, identifier, language and characteristics.
open class AVPlaybackUserInterfaceMediaSelectionOption: NSObject, NSCopying, NSSecureCoding, @unchecked Sendable {
    private let _displayName: String
    private let _identifier: String
    private let _language: Locale.Language?
    private let _characteristics: [AVMediaCharacteristic]

    public init(displayName: String, identifier: String, language: Locale.Language? = nil, mediaCharacteristics: [AVMediaCharacteristic] = []) {
        _displayName = displayName
        _identifier = identifier
        _language = language
        _characteristics = mediaCharacteristics
        super.init()
    }

    open var displayName: String { _displayName }
    open var identifier: String { _identifier }
    public var language: Locale.Language? { _language }
    open var mediaCharacteristics: [AVMediaCharacteristic] { _characteristics }

    open class var supportsSecureCoding: Bool { true }

    public required convenience init?(coder: NSCoder) {
        func string(_ key: String) -> String? {
            coder.containsValue(forKey: key) ? coder.decodeObject(of: [NSString.self], forKey: key).map { String(describing: $0) } : nil
        }
        guard let name = string("displayName"), let identifier = string("identifier") else { return nil }
        let language = string("language").map { Locale.Language(identifier: $0) }
        let stored = coder.containsValue(forKey: "mediaCharacteristics")
            ? coder.decodeObject(of: [NSArray.self, NSString.self], forKey: "mediaCharacteristics") as? [String] : nil
        let characteristics = (stored ?? []).map(AVMediaCharacteristic.init(rawValue:))
        self.init(displayName: name, identifier: identifier, language: language, mediaCharacteristics: characteristics)
    }

    open func encode(with coder: NSCoder) {
        coder.encode(_displayName as NSString, forKey: "displayName")
        coder.encode(_identifier as NSString, forKey: "identifier")
        if let language = _language { coder.encode(language.minimalIdentifier as NSString, forKey: "language") }
        coder.encode(_characteristics.map(\.rawValue) as NSArray, forKey: "mediaCharacteristics")
    }

    open func copy(with zone: NSZone? = nil) -> Any { self }

    open override func isEqual(_ object: Any?) -> Bool {
        guard let other = object as? AVPlaybackUserInterfaceMediaSelectionOption else { return false }
        return other._identifier == _identifier && other._displayName == _displayName && other._language == _language
            && other._characteristics == _characteristics
    }

    open override var hash: Int { _identifier.hashValue }
}
