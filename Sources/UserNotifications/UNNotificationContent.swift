import Foundation
import UniformTypeIdentifiers

// What a notification shows: its text, sound, badge, user info and attachments. Android posts the title, subtitle
// (as the notification's sub-text), body, the first image attachment and the badge number; the rest is kept and
// comes back with the notification.

/// How urgently a notification asks for attention. Android maps `.passive` to a silent channel; the other levels
/// post as ordinary notifications.
public enum UNNotificationInterruptionLevel: UInt, Sendable {
    case passive = 0, active, timeSensitive, critical
}

/// Something that can specialize a notification's content (communication intents on iOS). Nothing on Android
/// adopts it.
public protocol UNNotificationContentProviding: NSObjectProtocol {}

/// A notification's content, read-only; `UNMutableNotificationContent` is the one to fill in.
open class UNNotificationContent: NSObject, NSCopying, NSMutableCopying, NSSecureCoding, @unchecked Sendable {
    var _attachments: [UNNotificationAttachment] = []
    var _badge: NSNumber?
    var _body = ""
    var _categoryIdentifier = ""
    var _launchImageName = ""
    var _sound: UNNotificationSound?
    var _subtitle = ""
    var _threadIdentifier = ""
    var _title = ""
    var _userInfo: [AnyHashable: Any] = [:]
    var _summaryArgument = ""
    var _summaryArgumentCount = 0
    var _targetContentIdentifier: String?
    var _interruptionLevel: UNNotificationInterruptionLevel = .active
    var _relevanceScore: Double = 0
    var _filterCriteria: String?

    /// `required` so `self.init()` works through a metatype, as it does for the Objective-C class on iOS.
    public required override init() { super.init() }

    open var attachments: [UNNotificationAttachment] { _attachments }
    open var badge: NSNumber? { _badge }
    open var body: String { _body }
    open var categoryIdentifier: String { _categoryIdentifier }
    open var launchImageName: String { _launchImageName }
    open var sound: UNNotificationSound? { _sound }
    open var subtitle: String { _subtitle }
    open var threadIdentifier: String { _threadIdentifier }
    open var title: String { _title }
    open var userInfo: [AnyHashable: Any] { _userInfo }
    @available(*, deprecated, message: "Summary arguments are ignored")
    open var summaryArgument: String { _summaryArgument }
    @available(*, deprecated, message: "Summary arguments are ignored")
    open var summaryArgumentCount: Int { _summaryArgumentCount }
    open var targetContentIdentifier: String? { _targetContentIdentifier }
    open var interruptionLevel: UNNotificationInterruptionLevel { _interruptionLevel }
    open var relevanceScore: Double { _relevanceScore }
    open var filterCriteria: String? { _filterCriteria }

    /// Returns the content unchanged: no provider is supported on Android.
    open func updating(from provider: any UNNotificationContentProviding) throws -> UNNotificationContent {
        throw UNError(.contentProvidingObjectNotAllowed)
    }

    func _copyValues(to other: UNNotificationContent) {
        other._attachments = _attachments
        other._badge = _badge
        other._body = _body
        other._categoryIdentifier = _categoryIdentifier
        other._launchImageName = _launchImageName
        other._sound = _sound
        other._subtitle = _subtitle
        other._threadIdentifier = _threadIdentifier
        other._title = _title
        other._userInfo = _userInfo
        other._summaryArgument = _summaryArgument
        other._summaryArgumentCount = _summaryArgumentCount
        other._targetContentIdentifier = _targetContentIdentifier
        other._interruptionLevel = _interruptionLevel
        other._relevanceScore = _relevanceScore
        other._filterCriteria = _filterCriteria
    }

    /// An immutable copy, as on iOS (copying mutable content gives `UNNotificationContent`).
    open func copy(with zone: NSZone? = nil) -> Any {
        let copy = UNNotificationContent()
        _copyValues(to: copy)
        return copy
    }

    open func mutableCopy(with zone: NSZone? = nil) -> Any {
        let copy = UNMutableNotificationContent()
        _copyValues(to: copy)
        return copy
    }

    open override func isEqual(_ object: Any?) -> Bool {
        guard let other = object as? UNNotificationContent else { return false }
        return _UNCoding.contentJSON(self) as NSDictionary == _UNCoding.contentJSON(other) as NSDictionary
    }

    open override var hash: Int { _title.hashValue ^ _body.hashValue ^ _categoryIdentifier.hashValue }

    open override var description: String {
        "<UNNotificationContent: title: \(_quoted(_title)), subtitle: \(_quoted(_subtitle)), body: \(_quoted(_body)), "
            + "categoryIdentifier: \(_categoryIdentifier), threadIdentifier: \(_threadIdentifier), badge: \(_badge.map { "\($0)" } ?? "(null)"), "
            + "sound: \(_sound.map { "\($0)" } ?? "(null)"), attachments: \(_attachments.count), userInfo: \(_userInfo)>"
    }

    // MARK: NSSecureCoding

    public class var supportsSecureCoding: Bool { true }

    open func encode(with coder: NSCoder) {
        coder.encode(_UNCoding.text(_UNCoding.contentJSON(self)), forKey: "UNContent")
    }

    /// Decodes what `encode(with:)` wrote; a coder without it gives empty content (never nil).
    public required init?(coder: NSCoder) {
        super.init()
        if let text = coder.decodeObject(forKey: "UNContent") as? String, let json = _UNCoding.object(text) {
            _UNCoding.apply(json, to: self)
        }
    }
}

/// Content to fill in for a new notification request.
open class UNMutableNotificationContent: UNNotificationContent, @unchecked Sendable {
    public required init() { super.init() }
    public required init?(coder: NSCoder) { super.init(coder: coder) }

    open override var attachments: [UNNotificationAttachment] { get { _attachments } set { _attachments = newValue } }
    open override var badge: NSNumber? { get { _badge } set { _badge = newValue } }
    open override var body: String { get { _body } set { _body = newValue } }
    open override var categoryIdentifier: String { get { _categoryIdentifier } set { _categoryIdentifier = newValue } }
    open override var launchImageName: String { get { _launchImageName } set { _launchImageName = newValue } }
    open override var sound: UNNotificationSound? { get { _sound } set { _sound = newValue } }
    open override var subtitle: String { get { _subtitle } set { _subtitle = newValue } }
    open override var threadIdentifier: String { get { _threadIdentifier } set { _threadIdentifier = newValue } }
    open override var title: String { get { _title } set { _title = newValue } }
    open override var userInfo: [AnyHashable: Any] { get { _userInfo } set { _userInfo = newValue } }
    @available(*, deprecated, message: "Summary arguments are ignored")
    open override var summaryArgument: String { get { _summaryArgument } set { _summaryArgument = newValue } }
    @available(*, deprecated, message: "Summary arguments are ignored")
    open override var summaryArgumentCount: Int { get { _summaryArgumentCount } set { _summaryArgumentCount = newValue } }
    open override var targetContentIdentifier: String? { get { _targetContentIdentifier } set { _targetContentIdentifier = newValue } }
    open override var interruptionLevel: UNNotificationInterruptionLevel { get { _interruptionLevel } set { _interruptionLevel = newValue } }
    open override var relevanceScore: Double { get { _relevanceScore } set { _relevanceScore = newValue } }
    open override var filterCriteria: String? { get { _filterCriteria } set { _filterCriteria = newValue } }

    open override var description: String { "<UNMutableNotificationContent" + String(super.description.dropFirst("<UNNotificationContent".count)) }
}

func _quoted(_ text: String) -> String { text.isEmpty ? "(null)" : "\"\(text)\"" }

// MARK: Sounds

/// The name of a sound file in the app's bundle.
public struct UNNotificationSoundName: Hashable, RawRepresentable, Sendable {
    public var rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }
    public init(_ rawValue: String) { self.rawValue = rawValue }
}

/// A notification's sound. Android plays the channel's sound (the system default) for any of them: named and
/// critical sounds aren't played as such.
open class UNNotificationSound: NSObject, NSCopying, NSSecureCoding, @unchecked Sendable {
    let _name: String?
    let _critical: Bool
    let _ringtone: Bool
    let _volume: Float

    init(name: String?, critical: Bool = false, ringtone: Bool = false, volume: Float = 1) {
        _name = name
        _critical = critical
        _ringtone = ringtone
        _volume = volume
        super.init()
    }

    open class var `default`: UNNotificationSound { UNNotificationSound(name: nil) }
    open class var defaultRingtone: UNNotificationSound { UNNotificationSound(name: nil, ringtone: true) }
    open class var defaultCritical: UNNotificationSound { UNNotificationSound(name: nil, critical: true) }

    open class func defaultCriticalSound(withAudioVolume volume: Float) -> UNNotificationSound {
        UNNotificationSound(name: nil, critical: true, volume: volume)
    }

    public convenience init(named name: UNNotificationSoundName) { self.init(name: name.rawValue) }

    open class func ringtoneSoundNamed(_ name: UNNotificationSoundName) -> UNNotificationSound {
        UNNotificationSound(name: name.rawValue, ringtone: true)
    }

    open class func criticalSoundNamed(_ name: UNNotificationSoundName) -> UNNotificationSound {
        UNNotificationSound(name: name.rawValue, critical: true)
    }

    open class func criticalSoundNamed(_ name: UNNotificationSoundName, withAudioVolume volume: Float) -> UNNotificationSound {
        UNNotificationSound(name: name.rawValue, critical: true, volume: volume)
    }

    open func copy(with zone: NSZone? = nil) -> Any { self }

    open override func isEqual(_ object: Any?) -> Bool {
        guard let other = object as? UNNotificationSound else { return false }
        return _name == other._name && _critical == other._critical && _ringtone == other._ringtone && _volume == other._volume
    }

    open override var hash: Int { (_name ?? "").hashValue ^ (_critical ? 1 : 0) }

    open override var description: String {
        "<UNNotificationSound: \(_name ?? "default")\(_critical ? ", critical" : "")\(_ringtone ? ", ringtone" : "")>"
    }

    var _json: [String: Any] {
        var json: [String: Any] = ["critical": _critical, "ringtone": _ringtone, "volume": Double(_volume)]
        json["name"] = _name
        return json
    }

    static func _make(_ json: [String: Any]) -> UNNotificationSound {
        UNNotificationSound(name: json["name"] as? String, critical: (json["critical"] as? Bool) ?? false,
                            ringtone: (json["ringtone"] as? Bool) ?? false, volume: Float((json["volume"] as? Double) ?? 1))
    }

    public static var supportsSecureCoding: Bool { true }
    open func encode(with coder: NSCoder) { coder.encode(_UNCoding.text(_json), forKey: "UNSound") }
    public required convenience init?(coder: NSCoder) {
        let json = (coder.decodeObject(forKey: "UNSound") as? String).flatMap(_UNCoding.object) ?? [:]
        let made = UNNotificationSound._make(json)
        self.init(name: made._name, critical: made._critical, ringtone: made._ringtone, volume: made._volume)
    }
}

// MARK: Attachments

public let UNNotificationAttachmentOptionsTypeHintKey = "typeHint"
public let UNNotificationAttachmentOptionsThumbnailHiddenKey = "thumbnailHidden"
public let UNNotificationAttachmentOptionsThumbnailClippingRectKey = "thumbnailClippingRect"
public let UNNotificationAttachmentOptionsThumbnailTimeKey = "thumbnailTime"

/// A file shown with a notification. Android shows the first image attachment as the notification's large icon and
/// expanded picture; audio and video attachments are kept but not played.
open class UNNotificationAttachment: NSObject, NSCopying, NSSecureCoding, @unchecked Sendable {
    public let identifier: String
    public let url: URL
    /// The file's uniform type identifier, e.g. `public.jpeg`.
    public let type: String

    init(identifier: String, url: URL, type: String) {
        self.identifier = identifier
        self.url = url
        self.type = type
        super.init()
    }

    /// Checks the file as iOS does: it must exist, be of a supported image, audio or video type (from
    /// `UNNotificationAttachmentOptionsTypeHintKey` or the filename extension) and be within that kind's size limit
    /// (10 MB for images, 5 MB for audio, 50 MB for video). Unlike iOS, the file isn't moved: the notification
    /// center copies it into its own folder when the request is added, and the original stays.
    public convenience init(identifier: String, url: URL, options: [AnyHashable: Any]? = nil) throws {
        guard url.isFileURL else { throw UNError(.attachmentInvalidURL) }
        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: url.path, isDirectory: &isDirectory), !isDirectory.boolValue else {
            throw UNError(.attachmentInvalidURL)
        }
        let hint = options?[UNNotificationAttachmentOptionsTypeHintKey] as? String
        guard let type = (hint.flatMap(UTType.init) ?? UTType(filenameExtension: url.pathExtension)) else {
            throw UNError(.attachmentUnrecognizedType)
        }
        let limit: Int
        if type.conforms(to: .image) { limit = 10_000_000 }
        else if type.conforms(to: .audio) { limit = 5_000_000 }
        else if type.conforms(to: .movie) || type.conforms(to: .audiovisualContent) { limit = 50_000_000 }
        else { throw UNError(.attachmentUnrecognizedType) }
        let size = ((try? FileManager.default.attributesOfItem(atPath: url.path))?[.size] as? NSNumber)?.intValue ?? 0
        guard size > 0, size <= limit else { throw UNError(.attachmentInvalidFileSize) }
        self.init(identifier: identifier.isEmpty ? UUID().uuidString : identifier, url: url, type: type.identifier)
    }

    var _isImage: Bool { UTType(type)?.conforms(to: .image) ?? false }

    open func copy(with zone: NSZone? = nil) -> Any { self }

    open override func isEqual(_ object: Any?) -> Bool {
        guard let other = object as? UNNotificationAttachment else { return false }
        return identifier == other.identifier && url == other.url && type == other.type
    }

    open override var hash: Int { identifier.hashValue ^ url.hashValue }

    open override var description: String { "<UNNotificationAttachment: identifier: \(identifier), url: \(url.path), type: \(type)>" }

    var _json: [String: Any] { ["id": identifier, "url": url.absoluteString, "type": type] }

    static func _make(_ json: [String: Any]) -> UNNotificationAttachment? {
        guard let id = json["id"] as? String, let text = json["url"] as? String, let url = URL(string: text) else { return nil }
        return UNNotificationAttachment(identifier: id, url: url, type: (json["type"] as? String) ?? "public.data")
    }

    public static var supportsSecureCoding: Bool { true }
    open func encode(with coder: NSCoder) { coder.encode(_UNCoding.text(_json), forKey: "UNAttachment") }
    public required convenience init?(coder: NSCoder) {
        guard let json = (coder.decodeObject(forKey: "UNAttachment") as? String).flatMap(_UNCoding.object),
              let made = UNNotificationAttachment._make(json) else { return nil }
        self.init(identifier: made.identifier, url: made.url, type: made.type)
    }
}

// MARK: Errors

public let UNErrorDomain = "UNErrorDomain"

/// An error from the notification center or an attachment.
public struct UNError: CustomNSError, Hashable, Sendable {
    public enum Code: Int, Sendable {
        case notificationsNotAllowed = 1
        case attachmentInvalidURL = 100
        case attachmentUnrecognizedType
        case attachmentInvalidFileSize
        case attachmentNotInDataStore
        case attachmentMoveIntoDataStoreFailed
        case attachmentCorrupt
        case notificationInvalidNoDate = 1400
        case notificationInvalidNoContent
        case contentProvidingObjectNotAllowed = 1500
        case contentProvidingInvalid
        case badgeInputInvalid = 1600
    }

    public let code: Code
    public init(_ code: Code) { self.code = code }

    public static var errorDomain: String { UNErrorDomain }
    public var errorCode: Int { code.rawValue }
    public var errorUserInfo: [String: Any] { [:] }

    public static var notificationsNotAllowed: Code { .notificationsNotAllowed }
    public static var attachmentInvalidURL: Code { .attachmentInvalidURL }
    public static var attachmentUnrecognizedType: Code { .attachmentUnrecognizedType }
    public static var attachmentInvalidFileSize: Code { .attachmentInvalidFileSize }
    public static var attachmentNotInDataStore: Code { .attachmentNotInDataStore }
    public static var attachmentMoveIntoDataStoreFailed: Code { .attachmentMoveIntoDataStoreFailed }
    public static var attachmentCorrupt: Code { .attachmentCorrupt }
    public static var notificationInvalidNoDate: Code { .notificationInvalidNoDate }
    public static var notificationInvalidNoContent: Code { .notificationInvalidNoContent }
    public static var contentProvidingObjectNotAllowed: Code { .contentProvidingObjectNotAllowed }
    public static var contentProvidingInvalid: Code { .contentProvidingInvalid }
    public static var badgeInputInvalid: Code { .badgeInputInvalid }

}
